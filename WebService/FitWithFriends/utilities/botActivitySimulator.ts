'use strict';

/*
    Simulates believable, varied activity for bot users in public competitions, and decides
    which bots join each public competition and when.

    Everything here is deterministic: a bot's "persona" is derived from its user id, its plan for
    a day from (user id, date), and a competition's bot roster from the competition id. That means
    the hourly daily-tasks run can recompute "where should this bot be by now?" on every run
    without storing any extra state, and re-running the same hour never double counts.

    All times are in US Eastern, matching how bot activity summaries were dated before.
*/

/* ───────────────────────── Seeded randomness ───────────────────────── */

/** 32-bit string hash (cyrb53, truncated). Stable across runs and Node versions. */
export function hashString(value: string): number {
    let h1 = 0xdeadbeef ^ 0;
    let h2 = 0x41c6ce57 ^ 0;
    for (let i = 0; i < value.length; i++) {
        const ch = value.charCodeAt(i);
        h1 = Math.imul(h1 ^ ch, 2654435761);
        h2 = Math.imul(h2 ^ ch, 1597334677);
    }
    h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
    h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
    return (h1 ^ h2) >>> 0;
}

export type Rng = () => number;

/** mulberry32: small, fast seeded PRNG returning floats in [0, 1). */
function mulberry32(seed: number): Rng {
    let a = seed >>> 0;
    return () => {
        a = (a + 0x6d2b79f5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

export function seededRng(...keys: string[]): Rng {
    return mulberry32(hashString(keys.join('|')));
}

function uniform(rng: Rng, min: number, max: number): number {
    return min + rng() * (max - min);
}

function randInt(rng: Rng, min: number, max: number): number {
    return Math.floor(uniform(rng, min, max + 1));
}

function normal(rng: Rng, mean = 0, stdDev = 1): number {
    // Box-Muller; guard against log(0)
    const u1 = Math.max(rng(), 1e-12);
    const u2 = rng();
    return mean + stdDev * Math.sqrt(-2 * Math.log(u1)) * Math.cos(2 * Math.PI * u2);
}

function logNormal(rng: Rng, median: number, sigma: number): number {
    return median * Math.exp(normal(rng, 0, sigma));
}

function clamp(value: number, min: number, max: number): number {
    return Math.min(max, Math.max(min, value));
}

function weightedPick<T>(rng: Rng, options: [T, number][]): T {
    const total = options.reduce((sum, [, w]) => sum + w, 0);
    let roll = rng() * total;
    for (const [value, weight] of options) {
        roll -= weight;
        if (roll < 0) return value;
    }
    return options[options.length - 1][0];
}

/* ───────────────────────── Workout types ───────────────────────── */

// HKWorkoutActivityType raw values
export const WorkoutType = {
    cycling: 13,
    elliptical: 16,
    functionalStrengthTraining: 20,
    hiking: 24,
    rowing: 35,
    running: 37,
    swimming: 46,
    traditionalStrengthTraining: 50,
    walking: 52,
    yoga: 57,
    highIntensityIntervalTraining: 63,
} as const;

// Workout distance unit enum - must match Clients/iOS/.../Data/Model/Unit.swift.
// Real iOS clients report distance workouts in miles, so bots do too.
export const UNIT_MILE = 1;
const METERS_PER_MILE = 1609.344;

interface WorkoutTypeProfile {
    /** Typical duration range in minutes */
    minutes: [number, number];
    /** Active kcal per minute for an average person */
    kcalPerMinute: [number, number];
    /** Speed range in mph; undefined for workouts without distance */
    mph?: [number, number];
    /** Steps per minute while doing the workout (0 for non-step workouts) */
    stepsPerMinute: number;
    /** Whether the workout distance also counts as walking/running distance */
    countsAsWalkingRunning: boolean;
    /** Fraction of workout minutes that count toward the exercise ring */
    exerciseFraction: [number, number];
}

const WORKOUT_PROFILES: Record<number, WorkoutTypeProfile> = {
    [WorkoutType.running]: { minutes: [18, 70], kcalPerMinute: [10, 14], mph: [5, 7.5], stepsPerMinute: 165, countsAsWalkingRunning: true, exerciseFraction: [0.95, 1] },
    [WorkoutType.walking]: { minutes: [20, 65], kcalPerMinute: [3.5, 5.5], mph: [2.8, 3.8], stepsPerMinute: 110, countsAsWalkingRunning: true, exerciseFraction: [0.4, 0.9] },
    [WorkoutType.hiking]: { minutes: [45, 150], kcalPerMinute: [5.5, 8], mph: [1.8, 2.8], stepsPerMinute: 100, countsAsWalkingRunning: true, exerciseFraction: [0.7, 0.95] },
    [WorkoutType.cycling]: { minutes: [25, 95], kcalPerMinute: [7, 11], mph: [10, 17], stepsPerMinute: 0, countsAsWalkingRunning: false, exerciseFraction: [0.85, 1] },
    [WorkoutType.swimming]: { minutes: [20, 55], kcalPerMinute: [7, 10], mph: [1.2, 2], stepsPerMinute: 0, countsAsWalkingRunning: false, exerciseFraction: [0.9, 1] },
    [WorkoutType.rowing]: { minutes: [15, 45], kcalPerMinute: [8, 11], mph: [6, 8], stepsPerMinute: 0, countsAsWalkingRunning: false, exerciseFraction: [0.9, 1] },
    [WorkoutType.elliptical]: { minutes: [20, 50], kcalPerMinute: [7, 10], mph: [4, 6], stepsPerMinute: 0, countsAsWalkingRunning: false, exerciseFraction: [0.85, 1] },
    [WorkoutType.traditionalStrengthTraining]: { minutes: [30, 80], kcalPerMinute: [4, 6.5], stepsPerMinute: 10, countsAsWalkingRunning: false, exerciseFraction: [0.55, 0.85] },
    [WorkoutType.functionalStrengthTraining]: { minutes: [25, 60], kcalPerMinute: [6, 9], stepsPerMinute: 25, countsAsWalkingRunning: false, exerciseFraction: [0.8, 1] },
    [WorkoutType.highIntensityIntervalTraining]: { minutes: [15, 40], kcalPerMinute: [10, 13], stepsPerMinute: 60, countsAsWalkingRunning: false, exerciseFraction: [0.95, 1] },
    [WorkoutType.yoga]: { minutes: [20, 70], kcalPerMinute: [2.5, 4], stepsPerMinute: 0, countsAsWalkingRunning: false, exerciseFraction: [0.2, 0.6] },
};

/* ───────────────────────── Personas ───────────────────────── */

export type Archetype = 'couchStarter' | 'casual' | 'walker' | 'runner' | 'gymGoer' | 'cyclist' | 'athlete';

const ARCHETYPES: [Archetype, number][] = [
    ['couchStarter', 12],
    ['casual', 26],
    ['walker', 18],
    ['runner', 14],
    ['gymGoer', 16],
    ['cyclist', 6],
    ['athlete', 8],
];

interface ArchetypeProfile {
    /** Median overall activity multiplier */
    activityMedian: number;
    /** Range of workout days per week */
    workoutDaysPerWeek: [number, number];
    /** Workout types this archetype tends to do, with weights */
    workoutTypes: [number, number][];
}

const ARCHETYPE_PROFILES: Record<Archetype, ArchetypeProfile> = {
    couchStarter: { activityMedian: 0.55, workoutDaysPerWeek: [0, 1.5], workoutTypes: [[WorkoutType.walking, 6], [WorkoutType.yoga, 2], [WorkoutType.elliptical, 1]] },
    casual: { activityMedian: 0.8, workoutDaysPerWeek: [1, 3], workoutTypes: [[WorkoutType.walking, 5], [WorkoutType.traditionalStrengthTraining, 2], [WorkoutType.elliptical, 2], [WorkoutType.yoga, 2], [WorkoutType.cycling, 1]] },
    walker: { activityMedian: 0.95, workoutDaysPerWeek: [3, 6], workoutTypes: [[WorkoutType.walking, 8], [WorkoutType.hiking, 2], [WorkoutType.yoga, 1]] },
    runner: { activityMedian: 1.15, workoutDaysPerWeek: [3, 5.5], workoutTypes: [[WorkoutType.running, 8], [WorkoutType.walking, 2], [WorkoutType.traditionalStrengthTraining, 1], [WorkoutType.cycling, 1]] },
    gymGoer: { activityMedian: 1.05, workoutDaysPerWeek: [3, 5.5], workoutTypes: [[WorkoutType.traditionalStrengthTraining, 6], [WorkoutType.functionalStrengthTraining, 3], [WorkoutType.highIntensityIntervalTraining, 2], [WorkoutType.elliptical, 1], [WorkoutType.rowing, 1]] },
    cyclist: { activityMedian: 1.1, workoutDaysPerWeek: [2.5, 5], workoutTypes: [[WorkoutType.cycling, 8], [WorkoutType.walking, 1], [WorkoutType.traditionalStrengthTraining, 1]] },
    athlete: { activityMedian: 1.4, workoutDaysPerWeek: [5, 6.5], workoutTypes: [[WorkoutType.running, 4], [WorkoutType.swimming, 2], [WorkoutType.cycling, 3], [WorkoutType.functionalStrengthTraining, 2], [WorkoutType.highIntensityIntervalTraining, 2], [WorkoutType.rowing, 1]] },
};

export interface BotPersona {
    archetype: Archetype;
    /** Overall activity multiplier (1.0 = typical) */
    activityLevel: number;
    caloriesGoal: number;
    exerciseTimeGoal: number;
    standTimeGoal: number;
    /** Fractional Eastern hours, e.g. 6.5 = 6:30am */
    wakeHour: number;
    sleepHour: number;
    /** Typical non-workout active calories per day */
    baseCaloriesPerDay: number;
    /** Typical non-workout steps per day */
    baseStepsPerDay: number;
    /** Typical non-workout exercise minutes per day (brisk walking etc.) */
    baseExerciseMinutesPerDay: number;
    strideMeters: number;
    flightsPerDay: number;
    /** Chance of standing in any given waking hour */
    standChance: number;
    /** Expected workouts days per week */
    workoutDaysPerWeek: number;
    workoutTypes: [number, number][];
    /** Fractional Eastern hour they usually start working out */
    workoutHour: number;
    /** Multiplier on workout kcal/min (body size, intensity) */
    workoutIntensity: number;
    /** Multiplier on workout length */
    workoutLength: number;
    /** Activity multiplier on Saturday/Sunday */
    weekendFactor: number;
    /** Chance of a near-zero day (sick, forgot the watch, travel) */
    offDayChance: number;
    /** How much day-to-day activity varies (log-normal sigma) */
    dailyVariance: number;
}

const COMMON_MOVE_GOALS = [250, 300, 350, 400, 450, 500, 550, 600, 650, 700, 750, 800, 900, 1000];

function pickMoveGoal(rng: Rng, typicalDailyCalories: number): number {
    // People tend to set a goal near what they usually burn, often a bit aspirational.
    const target = typicalDailyCalories * uniform(rng, 0.8, 1.25);
    if (rng() < 0.7) {
        // Most people use a round number
        return COMMON_MOVE_GOALS.reduce((best, goal) =>
            Math.abs(goal - target) < Math.abs(best - target) ? goal : best);
    }
    // Others keep whatever Apple suggested, which can be any multiple of 10
    return Math.round(clamp(target, 180, 1200) / 10) * 10;
}

export function getBotPersona(botUserId: string): BotPersona {
    const rng = seededRng('persona', botUserId);
    const archetype = weightedPick(rng, ARCHETYPES);
    const profile = ARCHETYPE_PROFILES[archetype];

    const activityLevel = clamp(logNormal(rng, profile.activityMedian, 0.25), 0.3, 2.0);
    const baseCaloriesPerDay = Math.round(clamp(logNormal(rng, 290 * activityLevel, 0.15), 90, 900));
    const baseStepsPerDay = Math.round(clamp(logNormal(rng, 6000 * activityLevel, 0.2), 1800, 17000));
    const baseExerciseMinutesPerDay = clamp(logNormal(rng, 9 * activityLevel, 0.4), 1, 40);
    const workoutDaysPerWeek = uniform(rng, profile.workoutDaysPerWeek[0], profile.workoutDaysPerWeek[1]);
    const workoutIntensity = clamp(logNormal(rng, 1, 0.15), 0.75, 1.3);
    const workoutLength = clamp(logNormal(rng, 1, 0.15), 0.75, 1.3);

    // Rough average workout burn, so the move goal reflects workout habits too
    const typicalWorkoutCalories = 40 * 7.5 * workoutIntensity * workoutLength;
    const typicalDailyCalories = baseCaloriesPerDay + typicalWorkoutCalories * workoutDaysPerWeek / 7;

    const caloriesGoal = pickMoveGoal(rng, typicalDailyCalories);
    const exerciseTimeGoal = weightedPick(rng, [[30, 72], [20, 5], [25, 3], [35, 3], [40, 5], [45, 6], [60, 6]] as [number, number][]);
    const standTimeGoal = weightedPick(rng, [[12, 84], [10, 9], [8, 4], [11, 3]] as [number, number][]);

    const wakeHour = clamp(normal(rng, 6.6, 0.9), 4.75, 9.5);
    const sleepHour = clamp(normal(rng, 22.6, 0.75), 20.75, 24);

    const workoutSlot = weightedPick(rng, [['early', 30], ['lunch', 20], ['evening', 40], ['late', 10]] as [string, number][]);
    const workoutHourBySlot: Record<string, [number, number]> = {
        early: [wakeHour + 0.25, wakeHour + 1.5],
        lunch: [11.5, 13],
        evening: [16.75, 19],
        late: [19, Math.max(19.5, sleepHour - 1.5)],
    };
    const [slotStart, slotEnd] = workoutHourBySlot[workoutSlot];
    const workoutHour = clamp(uniform(rng, slotStart, slotEnd), wakeHour + 0.25, sleepHour - 1.25);

    return {
        archetype,
        activityLevel,
        caloriesGoal,
        exerciseTimeGoal,
        standTimeGoal,
        wakeHour,
        sleepHour,
        baseCaloriesPerDay,
        baseStepsPerDay,
        baseExerciseMinutesPerDay,
        strideMeters: uniform(rng, 0.62, 0.82),
        flightsPerDay: clamp(logNormal(rng, 6 * activityLevel, 0.5), 0, 30),
        standChance: uniform(rng, 0.5, 0.85),
        workoutDaysPerWeek,
        workoutTypes: profile.workoutTypes,
        workoutHour,
        workoutIntensity,
        workoutLength,
        weekendFactor: clamp(normal(rng, 1.0, 0.18), 0.65, 1.4),
        offDayChance: uniform(rng, 0.02, 0.1),
        dailyVariance: uniform(rng, 0.12, 0.32),
    };
}

/* ───────────────────────── Daily plan ───────────────────────── */

export interface PlannedWorkout {
    workoutType: number;
    /** Fractional Eastern hour the workout starts */
    startHour: number;
    durationSecs: number;
    caloriesBurned: number;
    /** Miles (as real clients report), or null for workouts without distance */
    distanceMiles: number | null;
    /** Exact distance, used for steps / walking-running distance */
    distanceMeters: number;
    exerciseMinutes: number;
    steps: number;
    countsAsWalkingRunning: boolean;
}

export interface BotDayPlan {
    caloriesGoal: number;
    exerciseTimeGoal: number;
    standTimeGoal: number;
    wakeHour: number;
    sleepHour: number;
    /** Non-workout totals for the whole day */
    baseCalories: number;
    baseSteps: number;
    baseExerciseMinutes: number;
    baseFlights: number;
    strideMeters: number;
    /** Relative activity weight for each hour 0-23 (0 while asleep) */
    hourWeights: number[];
    /** Whether the bot stands during each hour 0-23 */
    stoodHours: boolean[];
    workouts: PlannedWorkout[];
}

function isWeekend(dateStr: string): boolean {
    const day = new Date(`${dateStr}T12:00:00Z`).getUTCDay();
    return day === 0 || day === 6;
}

function planWorkout(rng: Rng, persona: BotPersona, workoutType: number, startHour: number): PlannedWorkout {
    const profile = WORKOUT_PROFILES[workoutType];
    const minutes = clamp(
        uniform(rng, profile.minutes[0], profile.minutes[1]) * persona.workoutLength,
        10, 180);
    const durationSecs = Math.round(minutes * 60 + uniform(rng, 0, 59));
    const kcalPerMinute = uniform(rng, profile.kcalPerMinute[0], profile.kcalPerMinute[1]) * persona.workoutIntensity;
    const caloriesBurned = Math.max(20, Math.round(minutes * kcalPerMinute));

    let distanceMiles: number | null = null;
    let distanceMeters = 0;
    if (profile.mph) {
        const miles = uniform(rng, profile.mph[0], profile.mph[1]) * (minutes / 60);
        distanceMeters = Math.round(miles * METERS_PER_MILE);
        distanceMiles = distanceMeters / METERS_PER_MILE;
    }

    return {
        workoutType,
        startHour,
        durationSecs,
        caloriesBurned,
        distanceMiles,
        distanceMeters,
        exerciseMinutes: Math.round(minutes * uniform(rng, profile.exerciseFraction[0], profile.exerciseFraction[1])),
        steps: Math.round(minutes * profile.stepsPerMinute * uniform(rng, 0.85, 1.1)),
        countsAsWalkingRunning: profile.countsAsWalkingRunning,
    };
}

/** Deterministic plan for one bot on one Eastern calendar date ("YYYY-MM-DD"). */
export function getBotDayPlan(botUserId: string, dateStr: string, persona: BotPersona = getBotPersona(botUserId)): BotDayPlan {
    const rng = seededRng('day', botUserId, dateStr);

    const offDay = rng() < persona.offDayChance;
    let dayFactor = offDay
        ? uniform(rng, 0.15, 0.45)
        : logNormal(rng, 1, persona.dailyVariance);
    if (isWeekend(dateStr)) dayFactor *= persona.weekendFactor;
    dayFactor = clamp(dayFactor, 0.1, 2.0);

    // Sleep schedule drifts a bit day to day, later on weekends
    const weekendShift = isWeekend(dateStr) ? uniform(rng, 0.25, 1.25) : 0;
    const wakeHour = clamp(persona.wakeHour + weekendShift + normal(rng, 0, 0.35), 4.5, 11);
    const sleepHour = clamp(persona.sleepHour + weekendShift / 2 + normal(rng, 0, 0.4), Math.max(20, wakeHour + 10), 24);

    // Workouts: at most one of each type per day (they're all saved with the same start time)
    const workouts: PlannedWorkout[] = [];
    const workoutChance = persona.workoutDaysPerWeek / 7;
    if (!offDay && rng() < workoutChance) {
        const count = rng() < 0.12 ? 2 : 1;
        const usedTypes = new Set<number>();
        let startHour = clamp(persona.workoutHour + normal(rng, 0, 0.6), wakeHour + 0.25, sleepHour - 1);
        for (let i = 0; i < count; i++) {
            const available = persona.workoutTypes.filter(([type]) => !usedTypes.has(type));
            if (available.length === 0) break;
            const workoutType = weightedPick(rng, available);
            usedTypes.add(workoutType);
            const workout = planWorkout(rng, persona, workoutType, startHour);
            // Finish before bedtime; skip it if there's no room left in the day
            workout.startHour = Math.min(workout.startHour, sleepHour - workout.durationSecs / 3600 - 0.1);
            if (workout.startHour < wakeHour + 0.25) break;
            workouts.push(workout);
            startHour = workout.startHour;
            // A second workout happens later in the day (or right after the first)
            startHour = clamp(
                startHour + workout.durationSecs / 3600 + (rng() < 0.5 ? uniform(rng, 0, 0.3) : uniform(rng, 3, 8)),
                wakeHour + 0.25, sleepHour - 0.75);
        }
    }

    // Hourly activity shape: nothing while asleep, bumps around commute, lunch and after work
    const hourWeights: number[] = [];
    for (let hour = 0; hour < 24; hour++) {
        const awake = Math.max(0, Math.min(hour + 1, sleepHour) - Math.max(hour, wakeHour));
        let weight = awake;
        if (weight > 0) {
            if (hour === Math.floor(wakeHour) || hour === Math.floor(wakeHour) + 1) weight *= 1.3;
            if (hour >= 11 && hour <= 13) weight *= 1.35;
            if (hour >= 16 && hour <= 18) weight *= 1.25;
            if (hour >= 20) weight *= 0.6;
            weight *= logNormal(rng, 1, 0.35);
        }
        hourWeights.push(weight);
    }

    // Stand hours: only full hours awake can count, and a workout hour always counts
    const stoodHours: boolean[] = [];
    for (let hour = 0; hour < 24; hour++) {
        const awakeWholeHour = hour >= Math.ceil(wakeHour) && hour + 1 <= sleepHour;
        const awakePartHour = hourWeights[hour] > 0;
        const duringWorkout = workouts.some(w => hour >= Math.floor(w.startHour) && hour < w.startHour + w.durationSecs / 3600);
        const chance = offDay ? persona.standChance * 0.4 : persona.standChance;
        const roll = rng();
        stoodHours.push(duringWorkout || (awakeWholeHour && roll < chance) || (awakePartHour && !awakeWholeHour && roll < chance * 0.5));
    }

    return {
        caloriesGoal: persona.caloriesGoal,
        exerciseTimeGoal: persona.exerciseTimeGoal,
        standTimeGoal: persona.standTimeGoal,
        wakeHour,
        sleepHour,
        baseCalories: Math.round(persona.baseCaloriesPerDay * dayFactor),
        baseSteps: Math.round(persona.baseStepsPerDay * dayFactor),
        baseExerciseMinutes: persona.baseExerciseMinutesPerDay * dayFactor,
        baseFlights: persona.flightsPerDay * dayFactor,
        strideMeters: persona.strideMeters,
        hourWeights,
        stoodHours,
        workouts,
    };
}

/* ───────────────────────── Progress through the day ───────────────────────── */

export interface BotActivitySnapshot {
    caloriesBurned: number;
    caloriesGoal: number;
    exerciseTime: number;
    exerciseTimeGoal: number;
    standTime: number;
    standTimeGoal: number;
    stepCount: number;
    distanceWalkingRunningMeters: number;
    flightsClimbed: number;
    /** Workouts that have finished by this time */
    completedWorkouts: PlannedWorkout[];
}

/** Fraction of the day's non-workout activity done by the given fractional Eastern hour. */
function dayProgress(plan: BotDayPlan, hourOfDay: number): number {
    const total = plan.hourWeights.reduce((sum, w) => sum + w, 0);
    if (total <= 0) return 0;
    let done = 0;
    for (let hour = 0; hour < 24; hour++) {
        // Share of this hour's awake time that has passed
        const awakeFrom = Math.max(hour, plan.wakeHour);
        const awakeUntil = Math.min(hour + 1, plan.sleepHour);
        if (awakeUntil <= awakeFrom) continue;
        done += plan.hourWeights[hour] * clamp((hourOfDay - awakeFrom) / (awakeUntil - awakeFrom), 0, 1);
    }
    return clamp(done / total, 0, 1);
}

/**
 * Cumulative totals the bot should show at the given fractional Eastern hour (0-24).
 * Never decreases as the hour increases, so the hourly upsert (which keeps the max) is consistent.
 */
export function getBotActivityAt(plan: BotDayPlan, hourOfDay: number): BotActivitySnapshot {
    const progress = dayProgress(plan, hourOfDay);
    const completedWorkouts = plan.workouts.filter(w => w.startHour + w.durationSecs / 3600 <= hourOfDay);

    const sum = (pick: (w: PlannedWorkout) => number) => completedWorkouts.reduce((total, w) => total + pick(w), 0);

    const baseSteps = plan.baseSteps * progress;
    const standTime = plan.stoodHours.filter((stood, hour) => stood && hour + 1 <= hourOfDay).length;

    return {
        caloriesBurned: Math.round(plan.baseCalories * progress + sum(w => w.caloriesBurned)),
        caloriesGoal: plan.caloriesGoal,
        exerciseTime: Math.round(plan.baseExerciseMinutes * progress + sum(w => w.exerciseMinutes)),
        exerciseTimeGoal: plan.exerciseTimeGoal,
        standTime,
        standTimeGoal: plan.standTimeGoal,
        stepCount: Math.round(baseSteps + sum(w => w.steps)),
        distanceWalkingRunningMeters: Math.round(baseSteps * plan.strideMeters + sum(w => w.countsAsWalkingRunning ? w.distanceMeters : 0)),
        flightsClimbed: Math.floor(plan.baseFlights * progress),
        completedWorkouts,
    };
}

/** Eastern calendar date ("YYYY-MM-DD") and fractional hour (0-24) for an instant. */
export function getEasternDateAndHour(now: Date): { dateStr: string; hourOfDay: number } {
    const parts = new Intl.DateTimeFormat('en-US', {
        timeZone: 'America/New_York',
        year: 'numeric', month: '2-digit', day: '2-digit',
        hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    }).formatToParts(now);
    const get = (type: string) => parts.find(p => p.type === type)?.value ?? '0';
    const dateStr = `${get('year')}-${get('month')}-${get('day')}`;
    const hourOfDay = parseInt(get('hour'), 10) + parseInt(get('minute'), 10) / 60;
    return { dateStr, hourOfDay };
}

/* ───────────────────────── Public competition rosters ───────────────────────── */

/** A DATE column comes back from pg as local midnight; turn it into UTC midnight of that calendar day. */
export function dateOnlyToUtcMidnight(value: Date | string): Date {
    if (value instanceof Date) {
        return new Date(Date.UTC(value.getFullYear(), value.getMonth(), value.getDate()));
    }
    return new Date(`${String(value).slice(0, 10)}T00:00:00.000Z`);
}

/** Share of all bots that join any one public competition */
export const BOT_ROSTER_FRACTION: [number, number] = [0.42, 0.86];

/**
 * How long before its start a weekly competition is listed, in hours: from midnight on Thursday
 * in US Eastern to midnight UTC on Monday (an hour less in winter). See
 * createWeeklyPublicCompetition in routes/admin.ts.
 */
export const LISTED_HOURS_BEFORE_START = 92;

/** Latest a bot joins, in hours after the competition starts */
export const BOT_MAX_JOIN_HOURS_AFTER_START = 72;

/**
 * How many bots should be in the given public competition. Varies per competition and
 * avoids round numbers (multiples of 5), which look staged.
 */
export function getBotRosterSize(competitionId: string, totalBots: number): number {
    if (totalBots <= 0) return 0;
    const rng = seededRng('roster-size', competitionId);
    let size = Math.round(totalBots * uniform(rng, BOT_ROSTER_FRACTION[0], BOT_ROSTER_FRACTION[1]));
    if (totalBots >= 20 && size % 5 === 0) {
        size += rng() < 0.5 ? -randInt(rng, 1, 2) : randInt(rng, 1, 2);
    }
    return clamp(size, 1, totalBots);
}

/**
 * The bots chosen for a public competition, each with the time they join.
 * Roughly a third join as soon as the competition is listed; the rest trickle in over the
 * next few days (some after it has started), the way real people find it.
 */
export function getBotRoster(competitionId: string, botUserIds: string[], competitionStartDate: Date): { userId: string; joinAt: Date }[] {
    const size = getBotRosterSize(competitionId, botUserIds.length);
    const ranked = [...botUserIds].sort((a, b) =>
        hashString(`roster|${competitionId}|${a}`) - hashString(`roster|${competitionId}|${b}`) || a.localeCompare(b));

    const hourMs = 60 * 60 * 1000;
    const listedAt = competitionStartDate.getTime() - LISTED_HOURS_BEFORE_START * hourMs;
    // Most have joined by a few hours after the start
    const mostJoinedHours = LISTED_HOURS_BEFORE_START + 6;

    return ranked.slice(0, size).map(userId => {
        const rng = seededRng('join', competitionId, userId);
        let offsetHours: number;
        const roll = rng();
        if (roll < 0.35) {
            offsetHours = 0;                                    // joins when it is first listed
        } else if (roll < 0.83) {
            offsetHours = uniform(rng, 0.5, mostJoinedHours);   // before or around the start
        } else {                                                // finds it a few days in
            offsetHours = uniform(rng, mostJoinedHours, LISTED_HOURS_BEFORE_START + BOT_MAX_JOIN_HOURS_AFTER_START);
        }
        return { userId, joinAt: new Date(listedAt + offsetHours * hourMs) };
    });
}
