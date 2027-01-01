'use strict';

/*
    Decides which of the workouts a phone sends are new.

    The app sends every workout since the start of the day of its last upload, so most uploads
    repeat workouts we already have. They're told apart by their exact start time.
*/

export interface WorkoutToSave {
    startDate: Date;
    /** The day it counts toward, as YYYY-MM-DD: the date where the person was (see getLocalDay) */
    day: string;
    caloriesBurned: number;
    workoutType: number;
    /** Seconds */
    duration: number;
    distance: number | null;
    unit: number | null;
}

export interface SavedWorkout {
    /**
     * The start_date column as YYYY-MM-DD. Rows saved before the switch to local days hold the
     * server's day instead, which is the next day for an evening in the Americas.
     */
    day: string;
    /** null for workouts saved before we stored start times */
    startTime: Date | null;
    caloriesBurned: number;
    workoutType: number;
    duration: number;
}

export interface WorkoutChanges {
    /** Workouts already saved without a start time: fill in the start time and exact distance */
    toUpdate: WorkoutToSave[];
    toInsert: WorkoutToSave[];
}

// Durations are rounded to the second, so a workout started right after another one can look
// like it overlaps it by up to a second.
const OVERLAP_TOLERANCE_MS = 1000;

/**
 * The calendar day a workout counts toward: the date on the person's own clock when it started.
 *
 * The app sends start times in the phone's time zone, e.g. "2026-12-29T19:30:00.000-0500", so
 * the offset in the text says which day it was there. A Date alone has lost that. Text without
 * an offset doesn't say where the person was, so it gets the UTC day.
 */
export function getLocalDay(startDateText: string, startDate: Date): string {
    const offset = /T.*([+-])(\d{2}):?(\d{2})$/.exec(startDateText);
    const offsetMinutes = offset ? (offset[1] === '-' ? -1 : 1) * (Number(offset[2]) * 60 + Number(offset[3])) : 0;
    return new Date(startDate.getTime() + offsetMinutes * 60 * 1000).toISOString().split('T')[0];
}

/**
 * The calendar day in the server's time zone. Every workout saved without a start time was filed
 * under this day, so it's how those rows are found again. New workouts use getLocalDay.
 */
export function getServerDay(startDate: Date): string {
    const pad = (value: number, length: number) => String(value).padStart(length, '0');
    return `${pad(startDate.getFullYear(), 4)}-${pad(startDate.getMonth() + 1, 2)}-${pad(startDate.getDate(), 2)}`;
}

/**
 * True when two workouts are recordings of the same activity: same type, and either the same
 * start or overlapping times. Nobody does two runs at once, so an overlap means that two apps
 * (e.g. the watch and a running app) recorded one run, which should only count once.
 */
function isSameActivity(
    a: { startTime: Date; duration: number; workoutType: number },
    b: { startTime: Date; duration: number; workoutType: number },
): boolean {
    if (a.workoutType !== b.workoutType) return false;
    const aStart = a.startTime.getTime();
    const bStart = b.startTime.getTime();
    if (aStart === bStart) return true;
    const [first, secondStart] = aStart < bStart ? [a, bStart] : [b, aStart];
    return first.startTime.getTime() + first.duration * 1000 - secondStart > OVERLAP_TOLERANCE_MS;
}

export function planWorkoutChanges(saved: SavedWorkout[], incoming: WorkoutToSave[]): WorkoutChanges {
    const counted: { startTime: Date; duration: number; workoutType: number }[] = [];
    const withoutStartTime: SavedWorkout[] = [];
    for (const workout of saved) {
        if (workout.startTime) {
            counted.push({ startTime: workout.startTime, duration: workout.duration, workoutType: workout.workoutType });
        } else {
            withoutStartTime.push(workout);
        }
    }

    const toUpdate: WorkoutToSave[] = [];
    const remaining: WorkoutToSave[] = [];

    // First match workouts that were saved without a start time. This has to finish before
    // anything is inserted, so that another recording of the same activity can't take its place
    // while the old row still counts.
    for (const workout of incoming) {
        const alreadyCounted = counted.some(c =>
            c.workoutType === workout.workoutType && c.startTime.getTime() === workout.startDate.getTime());
        const match = alreadyCounted ? -1 : withoutStartTime.findIndex(s =>
            s.day === getServerDay(workout.startDate)
            && s.workoutType === workout.workoutType
            && s.duration === workout.duration
            && s.caloriesBurned === workout.caloriesBurned);
        if (match === -1) {
            remaining.push(workout);
            continue;
        }
        withoutStartTime.splice(match, 1);
        toUpdate.push(workout);
        counted.push({ startTime: workout.startDate, duration: workout.duration, workoutType: workout.workoutType });
    }

    const toInsert: WorkoutToSave[] = [];
    remaining.sort((a, b) => a.startDate.getTime() - b.startDate.getTime());
    for (const workout of remaining) {
        const candidate = { startTime: workout.startDate, duration: workout.duration, workoutType: workout.workoutType };
        if (counted.some(c => isSameActivity(c, candidate))) continue;
        toInsert.push(workout);
        counted.push(candidate);
    }

    return { toUpdate, toInsert };
}
