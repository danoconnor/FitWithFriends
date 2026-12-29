import { getWorkoutDay, planWorkoutChanges, SavedWorkout, WorkoutToSave } from '../../utilities/workoutMatching';

const RUNNING = 37;
const WALKING = 52;
const MILE = 1;

function workout(start: string, overrides: Partial<WorkoutToSave> = {}): WorkoutToSave {
    return { startDate: new Date(start), caloriesBurned: 300, workoutType: RUNNING, duration: 1800, distance: 3.4, unit: MILE, ...overrides };
}

function savedCopy(w: WorkoutToSave, overrides: Partial<SavedWorkout> = {}): SavedWorkout {
    return {
        day: getWorkoutDay(w.startDate), startTime: w.startDate,
        caloriesBurned: w.caloriesBurned, workoutType: w.workoutType, duration: w.duration, ...overrides,
    };
}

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
