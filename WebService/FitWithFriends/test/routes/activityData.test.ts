import * as TestSQL from '../testUtilities/sql/testQueries.queries';
import * as RequestUtilities from '../testUtilities/testRequestUtilities';
import * as AuthUtilities from '../testUtilities/testAuthUtilities';
import { convertUserIdToBuffer } from '../../utilities/userHelpers';

/*
    Tests the /activityData routes
*/

// The userId that will be created in the database during the test setup
const testUserId = Math.random().toString().slice(2, 8);

beforeEach(async () => {
    try {
        await TestSQL.createUser({
            userId: convertUserIdToBuffer(testUserId),
            firstName: 'Test',
            maxActiveCompetitions: 10,
            isPro: false,
            createdDate: new Date()
        });
    } catch (error) {
        // Handle the error here
        console.log('Test setup failed: ' + error);
        throw error;
    }
});

afterEach(async () => {
    await TestSQL.clearDataForUser({ userId: convertUserIdToBuffer(testUserId) });
});

test('Add activityData happy path', async () => {
    const expectedData = {
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    };

    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [expectedData] }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
    
    // Validate that the data was inserted into the database
    const activityDatas = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(activityDatas.length).toBe(1);

    const activityData = activityDatas[0];
    expect(activityData).not.toBeUndefined();
    compareActivityDataResultToExpected(activityData, expectedData);
});

test('Add activityData update data for existing date', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    // Insert the initial data
    var response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Send an update for the same date, the DB should update the existing data
    const newUpdateData = {
        date: '2021-01-01',
        activeCaloriesBurned: 200,
        activeCaloriesGoal: 600,
        exerciseTime: 30,
        exerciseTimeGoal: 60,
        standTime: 20,
        standTimeGoal: 24
    };

    response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [newUpdateData] }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Validate that the data was updated in the database
    const activityDatas = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(activityDatas.length).toBe(1);
    
    const activityData = activityDatas[0];
    compareActivityDataResultToExpected(activityData, newUpdateData);
});

test('Add activityData for multiple days', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    const firstDayExpectedData = {
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    };
    const secondDayExpectedData = {
        date: '2021-01-02',
        activeCaloriesBurned: 200,
        activeCaloriesGoal: 600,
        exerciseTime: 30,
        exerciseTimeGoal: 60,
        standTime: 20,
        standTimeGoal: 24
    };

    var response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [firstDayExpectedData, secondDayExpectedData] }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Validate that the data was inserted into the database
    const activityDatas = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(activityDatas.length).toBe(2);

    const firstDayActivityDataResult = activityDatas.find(x => x.date.getUTCDate() === new Date(firstDayExpectedData.date).getUTCDate());
    expect(firstDayActivityDataResult).not.toBeUndefined();
    compareActivityDataResultToExpected(firstDayActivityDataResult, firstDayExpectedData);
    
    const secondDayActivityDataResult = activityDatas.find(x => x.date.getUTCDate() === new Date(secondDayExpectedData.date).getUTCDate());
    expect(secondDayActivityDataResult).not.toBeUndefined();
    compareActivityDataResultToExpected(secondDayActivityDataResult, secondDayExpectedData);
});

test('Add activityData missing token', async () => {
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', {
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12,
    });

    // The OAuth middleware treats the missing token as an invalid client request
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
});

test('Add activityData missing date', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData missing activeCaloriesBurned', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData missing activeCaloriesGoal', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData missing exerciseTime', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData missing exerciseTimeGoal', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData missing standTime', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData missing standTimeGoal', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add activityData invalid date', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [{
        date: 'invalid',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Could not parse date');
});

test('Add one workout', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    const expectedData = {
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    };

    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [expectedData] }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Validate that the data was inserted into the database
    const workouts = await TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(workouts.length).toBe(1);

    const workout = workouts[0];
    expect(workout).not.toBeUndefined();
    compareWorkoutResultToExpected(workout, expectedData);
});

test('Add multiple workouts', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    const expectedData = [
        {
            startDate: '2021-01-01',
            duration: 60 * 60,
            appleActivityTypeRawValue: 1,
            caloriesBurned: 354,
            distance: 5,
            unit: 1
        },
        {
            startDate: '2021-01-01',
            duration: 60 * 30,
            caloriesBurned: 200,
            appleActivityTypeRawValue: 2
        }
    ];

    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: expectedData }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Validate that the data was inserted into the database
    const workouts = await TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(workouts.length).toBe(2);

    const firstWorkout = workouts.find(x => x.workout_type === expectedData[0].appleActivityTypeRawValue);
    expect(firstWorkout).not.toBeUndefined();
    compareWorkoutResultToExpected(firstWorkout, expectedData[0]);

    const secondWorkout = workouts.find(x => x.workout_type === expectedData[1].appleActivityTypeRawValue);
    expect(secondWorkout).not.toBeUndefined();
    compareWorkoutResultToExpected(secondWorkout, expectedData[1]);
});

test('Add workout missing token', async () => {
    // No token on the request
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    }] });

    // The OAuth middleware treats the missing token as an invalid client request
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
});

test('Add workout missing startDate', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add workout malformed start date', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: 'invalid',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Could not parse date');
});

test('Add workout missing duration', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add workout missing appleActivityTypeRawValue', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        duration: 60 * 60,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add workout missing caloriesBurned', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        distance: 5,
        unit: 1
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('Missing required parameter');
});

test('Add workout missing distance', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        unit: 1
        // distance omitted: unit without distance is not valid
    }] },
    token);

    // distance and unit must both be provided or both be omitted
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('distance and unit must both be provided or both be omitted');
});

test('Add activityData duplicate dates in same batch - takes max values', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    // Two entries for the same date; each has some higher and some lower values
    const firstEntry = {
        date: '2021-01-01',
        activeCaloriesBurned: 200,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 60,
        standTime: 20,
        standTimeGoal: 12
    };
    const secondEntry = {
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 600,
        exerciseTime: 30,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 24
    };

    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [firstEntry, secondEntry] }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Should result in a single row with the max value of each field
    const activityDatas = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(activityDatas.length).toBe(1);

    const result = activityDatas[0];
    expect(result.calories_burned).toBe(200);
    expect(result.calories_goal).toBe(600);
    expect(result.exercise_time).toBe(30);
    expect(result.exercise_time_goal).toBe(60);
    expect(result.stand_time).toBe(20);
    expect(result.stand_time_goal).toBe(24);
});

test('Add activityData duplicate dates in same batch with other days - only deduplicates matching dates', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    const dupEntry1 = {
        date: '2021-01-01',
        activeCaloriesBurned: 100,
        activeCaloriesGoal: 500,
        exerciseTime: 15,
        exerciseTimeGoal: 30,
        standTime: 10,
        standTimeGoal: 12
    };
    const dupEntry2 = {
        date: '2021-01-01',
        activeCaloriesBurned: 200,
        activeCaloriesGoal: 400,
        exerciseTime: 25,
        exerciseTimeGoal: 60,
        standTime: 20,
        standTimeGoal: 8
    };
    const otherDayEntry = {
        date: '2021-01-02',
        activeCaloriesBurned: 50,
        activeCaloriesGoal: 300,
        exerciseTime: 5,
        exerciseTimeGoal: 20,
        standTime: 3,
        standTimeGoal: 10
    };

    const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values: [dupEntry1, dupEntry2, otherDayEntry] }, token);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    const activityDatas = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(activityDatas.length).toBe(2);

    // Duplicate date should be merged with max values
    const jan1Result = activityDatas.find(x => x.date.getUTCDate() === 1);
    expect(jan1Result).not.toBeUndefined();
    expect(jan1Result.calories_burned).toBe(200);
    expect(jan1Result.calories_goal).toBe(500);
    expect(jan1Result.exercise_time).toBe(25);
    expect(jan1Result.exercise_time_goal).toBe(60);
    expect(jan1Result.stand_time).toBe(20);
    expect(jan1Result.stand_time_goal).toBe(12);

    // Other day should be inserted as-is
    const jan2Result = activityDatas.find(x => x.date.getUTCDate() === 2);
    expect(jan2Result).not.toBeUndefined();
    compareActivityDataResultToExpected(jan2Result, otherDayEntry);
});

test('Add duplicate workout - second submission is ignored', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);

    const workout = {
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 1
    };

    // Submit the same workout twice
    const firstResponse = await RequestUtilities.makePostRequest('activityData/workouts', { values: [workout] }, token);
    expect({ status: firstResponse.status, body: firstResponse.data }).toEqual(expect.objectContaining({ status: 200 }));

    const secondResponse = await RequestUtilities.makePostRequest('activityData/workouts', { values: [workout] }, token);
    expect({ status: secondResponse.status, body: secondResponse.data }).toEqual(expect.objectContaining({ status: 200 }));

    // Only one row should exist in the database
    const workouts = await TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(workouts.length).toBe(1);
    compareWorkoutResultToExpected(workouts[0], workout);
});

test('Add workout missing unit', async () => {
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5
        // unit omitted: distance without unit is not valid
    }] },
    token);

    // distance and unit must both be provided or both be omitted
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('distance and unit must both be provided or both be omitted');
});

test('Add workout with unit=none (unit=0) and no distance - should succeed', async () => {
    // Regression test: iOS client sends unit=0 (HKUnit.none) for workout types that don't
    // track distance (e.g. strength training). The backend must treat unit=0 as equivalent
    // to no unit being provided and accept the workout.
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const expectedData = {
        startDate: '2021-01-01',
        duration: 60 * 30,
        appleActivityTypeRawValue: 42,
        caloriesBurned: 200,
        unit: 0
        // distance intentionally omitted
    };

    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [expectedData] }, token);
    console.log(response.data);
    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));

    const workouts = await TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(testUserId) });
    expect(workouts.length).toBe(1);
    compareWorkoutResultToExpected(workouts[0], expectedData);
});

test('Add workout with unit=none (unit=0) and distance provided - should fail', async () => {
    // unit=none paired with an actual distance value is still an invalid combination.
    const token = await AuthUtilities.getAccessTokenForUser(testUserId);
    const response = await RequestUtilities.makePostRequest('activityData/workouts', { values: [{
        startDate: '2021-01-01',
        duration: 60 * 60,
        appleActivityTypeRawValue: 1,
        caloriesBurned: 123,
        distance: 5,
        unit: 0  // none + distance is invalid
    }] },
    token);

    expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 400 }));
    expect(response.data.context).toContain('distance and unit must both be provided or both be omitted');
});

describe('day a summary counts toward', () => {
    function summary(date: string, values: object = {}) {
        return {
            date, activeCaloriesBurned: 100, activeCaloriesGoal: 500, exerciseTime: 15, exerciseTimeGoal: 30,
            standTime: 10, standTimeGoal: 12, stepCount: 0, ...values
        };
    }

    async function upload(values: any[]) {
        const token = await AuthUtilities.getAccessTokenForUser(testUserId);
        const response = await RequestUtilities.makePostRequest('activityData/dailySummary', { values }, token);
        expect({ status: response.status, body: response.data }).toEqual(expect.objectContaining({ status: 200 }));
    }

    // Each saved day with its steps. pg returns a DATE as midnight in this process's time zone.
    async function savedSteps() {
        const rows = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
        return Object.fromEntries(rows.map(row => [row.date.toLocaleDateString('en-CA'), row.step_count]));
    }

    test.each([
        ['New York', '-0500'],
        ['Honolulu', '-1000'],
        ['London', '+0000'],
        ['Berlin', '+0100'],
        ['India', '+0530'],
        ['Tokyo', '+0900'],
    ])('is the day on the phone in %s', async (_name, offset) => {
        await upload([summary(`2021-03-01T00:00:00.000${offset}`, { stepCount: 1000 }), summary(`2021-03-02T00:00:00.000${offset}`, { stepCount: 2000 })]);
        // The same day sent again later, with more steps
        await upload([summary(`2021-03-02T00:00:00.000${offset}`, { stepCount: 2500 })]);
        expect(await savedSteps()).toEqual({ '2021-03-01': 1000, '2021-03-02': 2500 });
    });

    test('keeps the days apart when the clocks change', async () => {
        await upload([
            summary('2021-03-28T00:00:00.000+0100', { stepCount: 1000 }),
            summary('2021-03-29T00:00:00.000+0200', { stepCount: 2000 }),
            summary('2021-03-30T00:00:00.000+0200', { stepCount: 3000 }),
        ]);
        expect(await savedSteps()).toEqual({ '2021-03-28': 1000, '2021-03-29': 2000, '2021-03-30': 3000 });
    });

    test('is the same day after flying from New York to Tokyo', async () => {
        await upload([summary('2021-03-01T00:00:00.000-0500', { stepCount: 1000 })]);
        await upload([summary('2021-03-01T00:00:00.000+0900', { stepCount: 1500 })]);
        expect(await savedSteps()).toEqual({ '2021-03-01': 1500 });
    });

    // Versions from before May 2026 send the rings and the steps of a day separately, with the
    // rings at midnight UTC
    test.each([
        ['New York', '2021-02-28T19:00:00.000-0500', '2021-03-01T00:00:00.000-0500'],
        ['Tokyo', '2021-03-01T09:00:00.000+0900', '2021-03-01T00:00:00.000+0900'],
    ])('puts rings and steps from an older app version together in %s', async (_name, ringsDate, stepsDate) => {
        await upload([
            summary(ringsDate, { activeCaloriesBurned: 300 }),
            summary(stepsDate, { activeCaloriesBurned: 0, activeCaloriesGoal: 0, stepCount: 4000 }),
        ]);
        expect(await savedSteps()).toEqual({ '2021-03-01': 4000 });
        const [row] = await TestSQL.getActivitySummariesForUser({ userId: convertUserIdToBuffer(testUserId) });
        expect(row.calories_burned).toBe(300);
    });
});

describe('Exact distances and several workouts a day', () => {
    // Same format as the iOS app: local time with milliseconds and an offset without a colon
    const morningRun = {
        startDate: '2021-03-01T07:15:30.250-0500', duration: 1800, appleActivityTypeRawValue: 37,
        caloriesBurned: 320, distance: 3.4000000000000004, unit: 1
    };
    const afternoonRun = {
        startDate: '2021-03-01T15:00:00.000-0500', duration: 1500, appleActivityTypeRawValue: 37,
        caloriesBurned: 250, distance: 2.6, unit: 1
    };

    async function upload(values: any[]) {
        const token = await AuthUtilities.getAccessTokenForUser(testUserId);
        return await RequestUtilities.makePostRequest('activityData/workouts', { values }, token);
    }

    async function savedWorkouts() {
        const workouts = await TestSQL.getWorkoutsForUser({ userId: convertUserIdToBuffer(testUserId) });
        return workouts.sort((a, b) => (a.start_time?.getTime() ?? 0) - (b.start_time?.getTime() ?? 0));
    }

    test('saves the exact distance and start time', async () => {
        const shortWalk = { ...morningRun, appleActivityTypeRawValue: 52, distance: 0.4 };
        expect((await upload([morningRun, shortWalk])).status).toBe(200);

        const workouts = await savedWorkouts();
        expect(workouts).toHaveLength(2);
        compareWorkoutResultToExpected(workouts.find(w => w.workout_type === 37), morningRun);
        compareWorkoutResultToExpected(workouts.find(w => w.workout_type === 52), shortWalk);
        expect(workouts[0].start_time.toISOString()).toBe('2021-03-01T12:15:30.250Z');
    });

    test('saves both runs on one day, in one upload or two', async () => {
        expect((await upload([morningRun])).status).toBe(200);
        expect((await upload([morningRun, afternoonRun])).status).toBe(200);
        expect((await savedWorkouts()).map(w => w.distance)).toEqual([morningRun.distance, 2.6]);

        const nextDay = [morningRun, afternoonRun].map(w => ({ ...w, startDate: w.startDate.replace('03-01', '03-02') }));
        expect((await upload(nextDay)).status).toBe(200);
        expect(await savedWorkouts()).toHaveLength(4);
    });

    test('saves a workout that is sent again only once, also when sent at the same moment', async () => {
        const responses = await Promise.all(Array.from({ length: 6 }, () => upload([afternoonRun, morningRun])));
        expect(responses.map(r => r.status)).toEqual([200, 200, 200, 200, 200, 200]);
        expect((await upload([morningRun, morningRun])).status).toBe(200);
        expect(await savedWorkouts()).toHaveLength(2);
    });

    test('recognises a workout saved before start times and exact distances were kept', async () => {
        await TestSQL.insertWorkout({
            userId: convertUserIdToBuffer(testUserId), startDate: '2021-03-01',
            caloriesBurned: 320, workoutType: 37, duration: 1800, distance: 3, unit: 1
        });

        expect((await upload([morningRun, afternoonRun])).status).toBe(200);
        expect((await savedWorkouts()).map(w => w.distance)).toEqual([morningRun.distance, 2.6]);
    });

    test('counts one run recorded by two apps once', async () => {
        const otherApp = { ...morningRun, startDate: '2021-03-01T07:15:41.000-0500', duration: 1785, distance: 3.37 };
        expect((await upload([morningRun, otherApp])).status).toBe(200);
        expect((await upload([otherApp])).status).toBe(200);
        expect(await savedWorkouts()).toHaveLength(1);
    });

    test('keeps the number of flights for stair workouts', async () => {
        const stairs = { ...morningRun, appleActivityTypeRawValue: 44, distance: 37, unit: 3 };
        expect((await upload([stairs])).status).toBe(200);
        expect((await upload([stairs])).status).toBe(200);
        const workouts = await savedWorkouts();
        expect(workouts).toHaveLength(1);
        compareWorkoutResultToExpected(workouts[0], stairs);
    });

    // The test server runs in UTC, like the live one, where it's already March 2 at 7 PM Eastern
    describe('day a workout counts toward', () => {
        const eveningRun = { ...morningRun, startDate: '2021-03-01T19:30:00.000-0500' };

        // pg returns a DATE as midnight in this process's time zone
        const savedDays = async () => (await savedWorkouts()).map(w => w.start_date.toLocaleDateString('en-CA'));

        test.each([
            ['evening in New York', '2021-03-01T19:30:00.000-0500'],
            ['late evening in Honolulu', '2021-03-01T23:30:00.000-1000'],
            ['early morning in Berlin', '2021-03-01T00:30:00.000+0100'],
            ['morning in Tokyo', '2021-03-01T07:00:00.000+0900'],
        ])('is the local day: %s', async (_name, startDate) => {
            expect((await upload([{ ...morningRun, startDate }])).status).toBe(200);
            expect(await savedDays()).toEqual(['2021-03-01']);
            expect((await savedWorkouts())[0].start_time.toISOString()).toBe(new Date(startDate).toISOString());
        });

        test('an evening workout saved before the change, without a start time, is not added again', async () => {
            await TestSQL.insertWorkout({
                userId: convertUserIdToBuffer(testUserId), startDate: '2021-03-02',
                caloriesBurned: 320, workoutType: 37, duration: 1800, distance: 3, unit: 1
            });

            for (let i = 0; i < 2; i++) {
                expect((await upload([eveningRun])).status).toBe(200);
                expect((await savedWorkouts()).map(w => w.distance)).toEqual([eveningRun.distance]);
                expect(await savedDays()).toEqual(['2021-03-02']);
            }
        });

        test('a workout already saved under another day is not added again', async () => {
            // Without an offset this is filed under the UTC day, like the server did before
            expect((await upload([{ ...eveningRun, startDate: '2021-03-02T00:30:00.000Z' }])).status).toBe(200);
            expect(await savedDays()).toEqual(['2021-03-02']);

            // Sent again from New York, and after flying to Tokyo
            expect((await upload([eveningRun])).status).toBe(200);
            expect((await upload([{ ...eveningRun, startDate: '2021-03-02T09:30:00.000+0900' }])).status).toBe(200);
            // The same run recorded by another app
            expect((await upload([{ ...eveningRun, startDate: '2021-03-01T19:30:20.000-0500', duration: 1770 }])).status).toBe(200);
            expect(await savedDays()).toEqual(['2021-03-02']);
        });
    });

    test('rejects a distance that is not a positive number', async () => {
        for (const distance of ['far', -1]) {
            const response = await upload([{ ...morningRun, distance }]);
            expect(response.status).toBe(400);
            expect(response.data.context).toContain('Invalid distance');
        }
        expect(await savedWorkouts()).toHaveLength(0);
    });
});

// Helpers

function compareActivityDataResultToExpected(result: TestSQL.IGetActivitySummariesForUserResult, expected: any) {
    expect(result.calories_burned).toBe(expected.activeCaloriesBurned);
    expect(result.calories_goal).toBe(expected.activeCaloriesGoal);
    expect(result.exercise_time).toBe(expected.exerciseTime);
    expect(result.exercise_time_goal).toBe(expected.exerciseTimeGoal);
    expect(result.stand_time).toBe(expected.standTime);
    expect(result.stand_time_goal).toBe(expected.standTimeGoal);
}

function compareWorkoutResultToExpected(result: TestSQL.IGetWorkoutsForUserResult, expected: any) {
    expect(result.duration).toBe(expected.duration);
    expect(result.workout_type).toBe(expected.appleActivityTypeRawValue);
    expect(result.calories_burned).toBe(expected.caloriesBurned);

    // The db returns null for distance and unit if they are not provided
    // so we need to check for undefined in the expected data
    expect(result.distance).toBe(expected.distance == undefined ? null : expected.distance);
    expect(result.unit).toBe(expected.unit == undefined ? null : expected.unit);
}