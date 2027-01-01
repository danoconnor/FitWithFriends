'use strict';
import type { Pool } from 'pg';
import { DatabaseConnectionPool } from './database';
import { getServerDay, planWorkoutChanges, WorkoutToSave } from './workoutMatching';

/**
 * Saves the workouts that we don't have yet for one user. Safe to call again with workouts that
 * were already saved.
 *
 * Works both before and after migration 005: until it has run, the old primary key still limits
 * a user to one workout per type and day, and a second one is skipped.
 */
export async function saveWorkouts(userId: Buffer, workouts: WorkoutToSave[], pool: Pool = DatabaseConnectionPool): Promise<void> {
    if (workouts.length === 0) return;

    const startTimes = workouts.map(workout => workout.startDate.getTime());
    const client = await pool.connect();
    try {
        await client.query('BEGIN');

        // One upload at a time per user, so that two at once (e.g. from an iPhone and an iPad)
        // can't both decide that the same activity is new.
        await client.query('SELECT 1 FROM users WHERE user_id = $1 FOR NO KEY UPDATE', [userId]);

        // Two days either side: one because a row's day can be the local or the server's day, and
        // one for workouts that run past midnight
        const saved = await client.query(
            `SELECT to_char(start_date, 'YYYY-MM-DD') AS day, start_time, workout_type, duration, calories_burned
             FROM workouts
             WHERE user_id = $1 AND start_date >= $2::date - 2 AND start_date <= $3::date + 2`,
            [userId, getServerDay(new Date(Math.min(...startTimes))), getServerDay(new Date(Math.max(...startTimes)))]);

        const { toUpdate, toInsert } = planWorkoutChanges(saved.rows.map(row => ({
            day: row.day,
            startTime: row.start_time,
            workoutType: row.workout_type,
            duration: row.duration,
            caloriesBurned: row.calories_burned,
        })), workouts);

        // These rows keep the day they were saved under
        for (const workout of toUpdate) {
            await client.query(
                `UPDATE workouts SET start_time = $1, distance = $2, unit = $3
                 WHERE user_id = $4 AND start_date = $5 AND workout_type = $6 AND start_time IS NULL
                   AND duration = $7 AND calories_burned = $8`,
                [workout.startDate, workout.distance, workout.unit,
                    userId, getServerDay(workout.startDate), workout.workoutType,
                    workout.duration, workout.caloriesBurned]);
        }

        for (const workout of toInsert) {
            await client.query(
                `INSERT INTO workouts(user_id, start_date, start_time, calories_burned, workout_type, duration, distance, unit)
                 VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
                 ON CONFLICT DO NOTHING`,
                [userId, workout.day, workout.startDate, workout.caloriesBurned,
                    workout.workoutType, workout.duration, workout.distance, workout.unit]);
        }

        await client.query('COMMIT');
    } catch (error) {
        await client.query('ROLLBACK').catch(() => { /* the connection is gone; report the first error */ });
        throw error;
    } finally {
        client.release();
    }
}
