import * as nodeCrypto from 'crypto';
import {
    getBotPersona,
    getBotDayPlan,
    getBotActivityAt,
    getBotRoster,
    getBotRosterSize,
    getEasternDateAndHour,
    dateOnlyToUtcMidnight,
    BOT_ROSTER_FRACTION,
    BOT_MAX_JOIN_HOURS_AFTER_START,
    LISTED_HOURS_BEFORE_START,
    UNIT_MILE,
} from '../../utilities/botActivitySimulator';
import { calculateRingsDailyPoints } from '../../utilities/competitionStandingsHelper';

/*
    Unit tests for the bot activity simulator. These check that bots look varied (different
    from each other and from day to day) while staying within believable human ranges.
*/

function makeBotId(seed: string): string {
    return nodeCrypto.createHash('md5').update(seed).digest('hex');
}

const botIds = Array.from({ length: 100 }, (_, i) => makeBotId(`bot-${i}`));
const week = ['2026-12-14', '2026-12-15', '2026-12-16', '2026-12-17', '2026-12-18', '2026-12-19', '2026-12-20'];

function stdDev(values: number[]): number {
    const mean = values.reduce((a, b) => a + b, 0) / values.length;
    return Math.sqrt(values.reduce((a, b) => a + (b - mean) ** 2, 0) / values.length);
}

describe('getBotPersona', () => {
    test('is stable for the same bot', () => {
        expect(getBotPersona(botIds[0])).toEqual(getBotPersona(botIds[0]));
    });

    test('gives bots varied goals and habits', () => {
        const personas = botIds.map(id => getBotPersona(id));
        expect(new Set(personas.map(p => p.caloriesGoal)).size).toBeGreaterThanOrEqual(8);
        expect(new Set(personas.map(p => p.exerciseTimeGoal)).size).toBeGreaterThanOrEqual(3);
        expect(new Set(personas.map(p => p.archetype)).size).toBeGreaterThanOrEqual(5);
        // Not everyone has the old 500 / 30 / 12 goals
        expect(personas.filter(p => p.caloriesGoal === 500).length).toBeLessThan(40);

        for (const p of personas) {
            expect(p.caloriesGoal).toBeGreaterThanOrEqual(180);
            expect(p.caloriesGoal).toBeLessThanOrEqual(1200);
            expect(p.wakeHour).toBeLessThan(p.sleepHour);
        }
    });
});

describe('getBotDayPlan / getBotActivityAt', () => {
    test('is deterministic for the same bot, date and hour', () => {
        const a = getBotActivityAt(getBotDayPlan(botIds[1], '2026-12-15'), 14.3);
        const b = getBotActivityAt(getBotDayPlan(botIds[1], '2026-12-15'), 14.3);
        expect(a).toEqual(b);
    });

    test('totals never go down as the day goes on', () => {
        for (const id of botIds.slice(0, 20)) {
            const plan = getBotDayPlan(id, '2026-12-16');
            let previous = getBotActivityAt(plan, 0);
            for (let hour = 0.25; hour <= 24; hour += 0.25) {
                const current = getBotActivityAt(plan, hour);
                expect(current.caloriesBurned).toBeGreaterThanOrEqual(previous.caloriesBurned);
                expect(current.exerciseTime).toBeGreaterThanOrEqual(previous.exerciseTime);
                expect(current.standTime).toBeGreaterThanOrEqual(previous.standTime);
                expect(current.stepCount).toBeGreaterThanOrEqual(previous.stepCount);
                expect(current.distanceWalkingRunningMeters).toBeGreaterThanOrEqual(previous.distanceWalkingRunningMeters);
                expect(current.flightsClimbed).toBeGreaterThanOrEqual(previous.flightsClimbed);
                expect(current.completedWorkouts.length).toBeGreaterThanOrEqual(previous.completedWorkouts.length);
                previous = current;
            }
        }
    });

    test('bots are inactive while asleep', () => {
        for (const id of botIds) {
            const plan = getBotDayPlan(id, '2026-12-17');
            const atWake = getBotActivityAt(plan, Math.floor(plan.wakeHour));
            expect(atWake.caloriesBurned).toBe(0);
            expect(atWake.stepCount).toBe(0);
            expect(atWake.standTime).toBe(0);

            const atBedtime = getBotActivityAt(plan, plan.sleepHour);
            const endOfDay = getBotActivityAt(plan, 24);
            expect(endOfDay.caloriesBurned).toBe(atBedtime.caloriesBurned);
            expect(endOfDay.stepCount).toBe(atBedtime.stepCount);
        }
    });

    test('stand hours never exceed the hours elapsed', () => {
        for (const id of botIds) {
            const plan = getBotDayPlan(id, '2026-12-18');
            for (let hour = 0; hour <= 24; hour++) {
                expect(getBotActivityAt(plan, hour + 0.3).standTime).toBeLessThanOrEqual(hour);
            }
        }
    });

    test('daily totals stay in believable human ranges', () => {
        for (const id of botIds) {
            for (const date of week) {
                const day = getBotActivityAt(getBotDayPlan(id, date), 24);
                expect(day.caloriesBurned).toBeLessThanOrEqual(3000);
                expect(day.exerciseTime).toBeLessThanOrEqual(240);
                expect(day.standTime).toBeLessThanOrEqual(19);
                expect(day.stepCount).toBeLessThanOrEqual(40000);
                expect(day.completedWorkouts.length).toBeLessThanOrEqual(2);
                // Smallint columns
                expect(day.caloriesBurned).toBeLessThan(32767);
            }
        }
    });

    test('bots end up with spread-out scores instead of all maxing out', () => {
        const weeklyPoints = botIds.map(id => week.reduce((total, date) => {
            const day = getBotActivityAt(getBotDayPlan(id, date), 24);
            return total + calculateRingsDailyPoints({
                calories_burned: day.caloriesBurned, calories_goal: day.caloriesGoal,
                exercise_time: day.exerciseTime, exercise_time_goal: day.exerciseTimeGoal,
                stand_time: day.standTime, stand_time_goal: day.standTimeGoal,
            });
        }, 0));

        const maxPossible = 600 * week.length;
        const maxedOut = weeklyPoints.filter(points => points >= maxPossible).length;
        expect(maxedOut).toBeLessThan(5);
        expect(new Set(weeklyPoints.map(p => Math.round(p))).size).toBeGreaterThan(90);
        expect(stdDev(weeklyPoints)).toBeGreaterThan(300);
    });

    test('the same bot varies from day to day', () => {
        let botsWithVariedDays = 0;
        for (const id of botIds) {
            const calories = week.map(date => getBotActivityAt(getBotDayPlan(id, date), 24).caloriesBurned);
            if (new Set(calories).size >= 5) botsWithVariedDays++;
        }
        expect(botsWithVariedDays).toBeGreaterThan(90);
    });

    test('workouts look like real synced workouts', () => {
        let workoutCount = 0;
        for (const id of botIds) {
            for (const date of week) {
                const { completedWorkouts } = getBotActivityAt(getBotDayPlan(id, date), 24);
                // All of a bot's workouts share a start time, so the type has to tell them apart
                expect(new Set(completedWorkouts.map(w => w.workoutType)).size).toBe(completedWorkouts.length);
                for (const workout of completedWorkouts) {
                    workoutCount++;
                    expect(workout.durationSecs).toBeGreaterThanOrEqual(10 * 60);
                    expect(workout.durationSecs).toBeLessThanOrEqual(181 * 60);
                    expect(workout.caloriesBurned).toBeGreaterThan(0);
                    if (workout.distanceMiles !== null) {
                        // The exact distance, like real uploads, and the same one that daily totals use
                        expect(workout.distanceMiles * 1609.344).toBeCloseTo(workout.distanceMeters, 6);
                        expect(workout.distanceMiles).toBeLessThan(60);
                    }
                }
            }
        }
        // Some bots rarely work out and some most days: on average a few per week
        expect(workoutCount / botIds.length).toBeGreaterThan(1.5);
        expect(workoutCount / botIds.length).toBeLessThan(5.5);
        expect(UNIT_MILE).toBe(1);
    });

    test('workouts only count once they have finished', () => {
        for (const id of botIds) {
            const plan = getBotDayPlan(id, '2026-12-19');
            for (const workout of plan.workouts) {
                const endHour = workout.startHour + workout.durationSecs / 3600;
                const during = getBotActivityAt(plan, (workout.startHour + endHour) / 2);
                expect(during.completedWorkouts).not.toContainEqual(workout);
                expect(getBotActivityAt(plan, endHour + 0.01).completedWorkouts).toContainEqual(workout);
            }
        }
    });
});

describe('getEasternDateAndHour', () => {
    test('converts to Eastern date and fractional hour', () => {
        expect(getEasternDateAndHour(new Date('2026-12-15T15:30:00Z'))).toEqual({ dateStr: '2026-12-15', hourOfDay: 10.5 });
        // Just after midnight Eastern is hour 0, not 24
        expect(getEasternDateAndHour(new Date('2026-12-16T05:17:00Z'))).toEqual({ dateStr: '2026-12-16', hourOfDay: 0 + 17 / 60 });
        // Still the previous day in Eastern
        expect(getEasternDateAndHour(new Date('2026-12-16T03:00:00Z')).dateStr).toBe('2026-12-15');
    });

    test('throws on an invalid date', () => {
        expect(() => getEasternDateAndHour(new Date('not-a-date'))).toThrow(RangeError);
    });
});

describe('dateOnlyToUtcMidnight', () => {
    test('handles strings and local-midnight dates', () => {
        expect(dateOnlyToUtcMidnight('2026-12-21').toISOString()).toBe('2026-12-21T00:00:00.000Z');
        expect(dateOnlyToUtcMidnight(new Date(2026, 11, 21)).toISOString()).toBe('2026-12-21T00:00:00.000Z');
    });
});

describe('public competition bot rosters', () => {
    const competitionIds = Array.from({ length: 50 }, (_, i) => `competition-${i}`);

    test('roster size varies, avoids round numbers and stays in range', () => {
        const sizes = competitionIds.map(id => getBotRosterSize(id, 100));
        for (const size of sizes) {
            expect(size % 5).not.toBe(0);
            expect(size).toBeGreaterThanOrEqual(Math.floor(100 * BOT_ROSTER_FRACTION[0]) - 2);
            expect(size).toBeLessThanOrEqual(Math.ceil(100 * BOT_ROSTER_FRACTION[1]) + 2);
        }
        expect(new Set(sizes).size).toBeGreaterThan(20);
    });

    test('roster size is stable for a competition', () => {
        expect(getBotRosterSize('abc', 100)).toBe(getBotRosterSize('abc', 100));
    });

    test('small bot pools still get at least one bot and never more than exist', () => {
        expect(getBotRosterSize('abc', 0)).toBe(0);
        for (const id of competitionIds) {
            const size = getBotRosterSize(id, 2);
            expect(size).toBeGreaterThanOrEqual(1);
            expect(size).toBeLessThanOrEqual(2);
        }
    });

    test('different competitions get different bots', () => {
        const start = new Date('2026-12-21T00:00:00Z');
        const a = new Set(getBotRoster('competition-a', botIds, start).map(r => r.userId));
        const b = new Set(getBotRoster('competition-b', botIds, start).map(r => r.userId));
        const overlap = [...a].filter(id => b.has(id)).length;
        expect(overlap).toBeLessThan(Math.min(a.size, b.size));
    });

    test('roster does not depend on the order bots are listed in', () => {
        const start = new Date('2026-12-21T00:00:00Z');
        const forward = getBotRoster('competition-x', botIds, start);
        const reversed = getBotRoster('competition-x', [...botIds].reverse(), start);
        expect(new Set(reversed.map(r => r.userId))).toEqual(new Set(forward.map(r => r.userId)));
    });

    test('bots join over several days instead of all at once', () => {
        const start = new Date('2026-12-21T00:00:00Z');
        const listedAt = start.getTime() - LISTED_HOURS_BEFORE_START * 60 * 60 * 1000;
        const roster = getBotRoster('competition-y', botIds, start);

        const joinedAtListing = roster.filter(r => r.joinAt.getTime() === listedAt).length;
        const joinedAfterStart = roster.filter(r => r.joinAt.getTime() > start.getTime()).length;
        expect(joinedAtListing).toBeGreaterThan(0);
        expect(joinedAtListing).toBeLessThan(roster.length);
        expect(joinedAfterStart).toBeGreaterThan(0);

        for (const entry of roster) {
            expect(entry.joinAt.getTime()).toBeGreaterThanOrEqual(listedAt);
            expect(entry.joinAt.getTime()).toBeLessThanOrEqual(start.getTime() + BOT_MAX_JOIN_HOURS_AFTER_START * 60 * 60 * 1000);
        }
    });

    test.each([
        ['winter', '2027-01-04', '2026-12-31T05:17:00Z'],
        ['summer', '2026-07-06', '2026-07-02T04:17:00Z'],
    ])('about a third have joined by the first run on Thursday, and more join each day (%s)', (_season, monday, firstRunOnThursday) => {
        const start = new Date(`${monday}T00:00:00Z`);
        const firstRun = new Date(firstRunOnThursday).getTime();
        const joinTimes = competitionIds.slice(0, 20).flatMap(id => getBotRoster(id, botIds, start)).map(r => r.joinAt.getTime());
        const shareJoinedBy = (time: number) => joinTimes.filter(t => t <= time).length / joinTimes.length;

        expect(shareJoinedBy(firstRun)).toBeGreaterThan(0.3);
        expect(shareJoinedBy(firstRun)).toBeLessThan(0.4);

        // Friday, Saturday and Sunday each bring new bots
        for (let day = 1; day <= 3; day++) {
            const dayMs = 24 * 60 * 60 * 1000;
            expect(shareJoinedBy(firstRun + day * dayMs)).toBeGreaterThan(shareJoinedBy(firstRun + (day - 1) * dayMs) + 0.05);
        }

        // Most are in when it starts, and some still find it afterwards
        expect(shareJoinedBy(start.getTime())).toBeGreaterThan(0.7);
        expect(shareJoinedBy(start.getTime())).toBeLessThan(0.9);
    });
});
