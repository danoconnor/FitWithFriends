import { getLocalDay, getServerDay, planWorkoutChanges, SavedWorkout, WorkoutToSave } from '../../utilities/workoutMatching';

const RUNNING = 37;
const WALKING = 52;
const MILE = 1;

function workout(start: string, overrides: Partial<WorkoutToSave> = {}): WorkoutToSave {
    return { startDate: new Date(start), day: getLocalDay(start, new Date(start)), caloriesBurned: 300, workoutType: RUNNING, duration: 1800, distance: 3.4, unit: MILE, ...overrides };
}

function savedCopy(w: WorkoutToSave, overrides: Partial<SavedWorkout> = {}): SavedWorkout {
    return {
        day: getServerDay(w.startDate), startTime: w.startDate,
        caloriesBurned: w.caloriesBurned, workoutType: w.workoutType, duration: w.duration, ...overrides,
    };
}

describe('getLocalDay', () => {
    test.each([
        ['evening in New York', '2026-12-29T19:30:00.000-0500', '2026-12-29'],
        ['last minute of the day in New York', '2026-12-29T23:59:59.999-0500', '2026-12-29'],
        ['first minute of the day in New York', '2026-12-30T00:00:00.000-0500', '2026-12-30'],
        ['summer evening in New York', '2026-07-04T20:15:00.000-0400', '2026-07-04'],
        ['before the clocks go back', '2026-11-01T01:30:00.000-0400', '2026-11-01'],
        ['evening after the clocks go back', '2026-11-01T19:30:00.000-0500', '2026-11-01'],
        ['afternoon in Honolulu', '2026-12-29T14:30:00.000-1000', '2026-12-29'],
        ['just after midnight in Berlin', '2026-12-29T00:30:00.000+0100', '2026-12-29'],
        ['early morning in India', '2026-12-29T05:00:00.000+0530', '2026-12-29'],
        ['morning in Kiribati, a day ahead of UTC', '2026-12-29T09:00:00.000+1400', '2026-12-29'],
        ['New Year\'s Eve', '2026-12-31T21:00:00.000-0800', '2026-12-31'],
        ['London in winter', '2026-12-29T23:30:00.000+0000', '2026-12-29'],
        ['offset with a colon', '2026-12-29T19:30:00-05:00', '2026-12-29'],
        ['no offset: the UTC day', '2026-12-30T00:30:00.000Z', '2026-12-30'],
        ['only a date', '2026-12-29', '2026-12-29'],
    ])('%s', (_name, text, expected) => {
        expect(getLocalDay(text, new Date(text))).toBe(expected);
    });
});

describe('planWorkoutChanges', () => {
    const morning = workout('2026-12-28T15:00:00.000Z');
    const evening = workout('2026-12-28T21:00:00.000Z', { duration: 1500, caloriesBurned: 250, distance: 2.6 });

    test('keeps two runs on one day', () => {
        expect(planWorkoutChanges([], [morning, evening])).toEqual({ toUpdate: [], toInsert: [morning, evening] });
    });

    test('skips workouts that are already saved', () => {
        expect(planWorkoutChanges([savedCopy(morning)], [morning, evening])).toEqual({ toUpdate: [], toInsert: [evening] });
    });

    test('skips a workout listed twice in one upload', () => {
        expect(planWorkoutChanges([], [morning, { ...morning }]).toInsert).toHaveLength(1);
    });

    test('matches a row saved without a start time instead of adding it again', () => {
        const old = savedCopy(morning, { startTime: null });
        expect(planWorkoutChanges([old], [evening, morning])).toEqual({ toUpdate: [morning], toInsert: [evening] });
    });

    test('a row without a start time stands for only one workout', () => {
        const twin = workout('2026-12-28T21:00:00.000Z');
        const old = savedCopy(morning, { startTime: null });
        expect(planWorkoutChanges([old], [morning, twin])).toEqual({ toUpdate: [morning], toInsert: [twin] });
    });

    test('leaves a row without a start time alone when it is a different workout', () => {
        const old = savedCopy(morning, { startTime: null });
        for (const other of [
            workout('2026-12-28T15:00:00.000Z', { duration: 1801 }),
            workout('2026-12-28T15:00:00.000Z', { caloriesBurned: 301 }),
            workout('2026-12-28T15:00:00.000Z', { workoutType: WALKING }),
            workout('2026-12-26T15:00:00.000Z'),
        ]) {
            expect(planWorkoutChanges([old], [other])).toEqual({ toUpdate: [], toInsert: [other] });
        }
    });

    test('finds an old row by the day the server filed it under, not the local day', () => {
        // 10:30 PM in Los Angeles. The tests run in New York, where it's already the next day.
        const lateRun = workout('2026-12-28T22:30:00.000-0800');
        expect(lateRun.day).toBe('2026-12-28');
        const old = savedCopy(lateRun, { startTime: null });
        expect(old.day).toBe('2026-12-29');
        expect(planWorkoutChanges([old], [lateRun])).toEqual({ toUpdate: [lateRun], toInsert: [] });
    });

    test('skips a workout that was saved under another day', () => {
        const lateRun = workout('2026-12-28T19:30:00.000-0500');
        for (const day of ['2026-12-27', '2026-12-28', '2026-12-29']) {
            expect(planWorkoutChanges([savedCopy(lateRun, { day })], [lateRun])).toEqual({ toUpdate: [], toInsert: [] });
        }
    });

    test('does not use up an old row for a workout that already has a start time', () => {
        const old = savedCopy(morning, { startTime: null });
        expect(planWorkoutChanges([savedCopy(morning), old], [morning])).toEqual({ toUpdate: [], toInsert: [] });
    });

    test('counts one run recorded by two apps once', () => {
        const otherApp = workout('2026-12-28T14:59:40.000Z', { duration: 1830, distance: 3.38 });
        expect(planWorkoutChanges([], [morning, otherApp]).toInsert).toHaveLength(1);
        expect(planWorkoutChanges([savedCopy(morning)], [otherApp]).toInsert).toHaveLength(0);
        // The old row still counts, so the other app's earlier recording must not be added next to it
        expect(planWorkoutChanges([savedCopy(morning, { startTime: null })], [otherApp, morning]))
            .toEqual({ toUpdate: [morning], toInsert: [] });
    });

    test('keeps back-to-back runs and overlapping workouts of different types', () => {
        const straightAfter = workout('2026-12-28T15:29:59.400Z');
        expect(planWorkoutChanges([], [morning, straightAfter]).toInsert).toHaveLength(2);
        const walk = workout('2026-12-28T15:05:00.000Z', { workoutType: WALKING });
        expect(planWorkoutChanges([], [morning, walk]).toInsert).toHaveLength(2);
    });
});
