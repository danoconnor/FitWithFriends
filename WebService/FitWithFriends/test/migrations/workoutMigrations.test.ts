import * as fs from 'fs';
import * as path from 'path';
import { Pool } from 'pg';
import { saveWorkouts } from '../../utilities/workoutStorage';
import { WorkoutToSave } from '../../utilities/workoutMatching';

/*
    Runs migrations 004 and 005 (and the rollback) against a database with the old workouts
    table that already holds rows, with the old and new inserts used at each step.
*/

const MIGRATIONS = path.join(__dirname, '../../../migrations');
const DATABASE = 'workout_migration_test';
const userId = Buffer.from('abcd01', 'hex');

const connection = {
    host: process.env.PGHOST,
    port: parseInt(process.env.PGPORT),
    user: process.env.PGUSER,
    password: process.env.PGPASSWORD,
};

let admin: Pool;
let pool: Pool;

const runMigration = (name: string) => pool.query(fs.readFileSync(path.join(MIGRATIONS, name), 'utf8'));

// What the web service ran before start_time existed
const oldInsert = (day: string, calories: number, duration: number, distance: number | null, type = 37) => pool.query(
    `INSERT INTO workouts(user_id, start_date, calories_burned, workout_type, duration, distance, unit)
     VALUES ($1, $2, $3, $4, $5, $6, $7)
     ON CONFLICT (user_id, start_date, workout_type) DO NOTHING`,
    [userId, day, calories, type, duration, distance, distance === null ? null : 1]);

const rows = async () => (await pool.query(
    `SELECT to_char(start_date, 'YYYY-MM-DD') AS day, distance, start_time IS NOT NULL AS timed
     FROM workouts ORDER BY start_date, start_time NULLS FIRST, workout_type`)).rows;

function run(start: string, caloriesBurned: number, duration: number, distance: number): WorkoutToSave {
    return { startDate: new Date(start), day: start.slice(0, 10), caloriesBurned, workoutType: 37, duration, distance, unit: 1 };
}

beforeAll(async () => {
    admin = new Pool({ ...connection, database: process.env.PGDATABASE });
    await admin.query(`DROP DATABASE IF EXISTS ${DATABASE}`);
    await admin.query(`CREATE DATABASE ${DATABASE}`);
    pool = new Pool({ ...connection, database: DATABASE });
    await pool.query(`
        CREATE TABLE public.users (user_id bytea PRIMARY KEY);
        CREATE TABLE public.workouts (
            user_id bytea NOT NULL,
            start_date date NOT NULL,
            workout_type smallint NOT NULL,
            duration integer NOT NULL,
            distance integer,
            unit smallint,
            calories_burned integer NOT NULL,
            CONSTRAINT workouts_distance_unit_check CHECK ((distance IS NULL) = (unit IS NULL or unit = 0))
        );
        ALTER TABLE ONLY public.workouts ADD CONSTRAINT workouts_pkey PRIMARY KEY (user_id, start_date, workout_type);
        ALTER TABLE ONLY public.workouts ADD CONSTRAINT "userId_fkey" FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;
    `);
    await pool.query('INSERT INTO users VALUES ($1)', [userId]);
});

afterAll(async () => {
    await pool?.end();
    await admin?.query(`DROP DATABASE IF EXISTS ${DATABASE}`);
    await admin?.end();
});

test('live upgrade keeps old workouts, loses no uploads on the way and can be rolled back', async () => {
    const morning = run('2026-12-28T15:00:00.000Z', 300, 1800, 3.4);
    const evening = run('2026-12-28T20:00:00.000Z', 210, 1500, 2.6);

    // Old schema, old service: rounded, and the evening run is dropped
    await oldInsert('2026-12-20', 100, 600, 1);
    await oldInsert('2026-12-20', 90, 900, null, 50);
    await oldInsert('2026-12-28', 300, 1800, 3);
    await oldInsert('2026-12-28', 210, 1500, 3);

    // Step 1: nothing is lost and the old service can still save workouts
    await runMigration('004_add_workout_start_time_and_exact_distance.sql');
    await oldInsert('2026-12-21', 110, 700, 2);
    await oldInsert('2026-12-21', 110, 700, 2);
    expect(await rows()).toEqual([
        { day: '2026-12-20', distance: 1, timed: false },
        { day: '2026-12-20', distance: null, timed: false },
        { day: '2026-12-21', distance: 2, timed: false },
        { day: '2026-12-28', distance: 3, timed: false },
    ]);

    // New service before step 2: the old row gets its exact distance, a second run still doesn't
    // fit, and nothing fails
    await saveWorkouts(userId, [morning, evening], pool);
    expect((await rows()).filter(r => r.day === '2026-12-28')).toEqual([
        { day: '2026-12-28', distance: 3.4, timed: true },
    ]);

    // Step 2: the next upload brings the second run, and repeating it changes nothing
    await runMigration('005_allow_same_type_workouts_on_one_day.sql');
    const expected = [
        { day: '2026-12-20', distance: 1, timed: false },
        { day: '2026-12-20', distance: null, timed: false },
        { day: '2026-12-21', distance: 2, timed: false },
        { day: '2026-12-28', distance: 3.4, timed: true },
        { day: '2026-12-28', distance: 2.6, timed: true },
    ];
    await saveWorkouts(userId, [morning, evening], pool);
    expect(await rows()).toEqual(expected);
    await saveWorkouts(userId, [evening, morning], pool);
    expect(await rows()).toEqual(expected);

    // Rollback: the old service can save again, and the extra run is set aside
    await runMigration('rollback/005_allow_same_type_workouts_on_one_day.sql');
    expect(await rows()).toEqual(expected.slice(0, 4));
    const removed = await pool.query('SELECT distance FROM workouts_removed_by_rollback');
    expect(removed.rows).toEqual([{ distance: 2.6 }]);
    await oldInsert('2026-12-29', 120, 800, 4);
    await oldInsert('2026-12-29', 120, 800, 4);
    expect(await rows()).toHaveLength(5);

    // And step 2 can be run again afterwards
    await runMigration('005_allow_same_type_workouts_on_one_day.sql');
    await saveWorkouts(userId, [morning, evening], pool);
    expect((await rows()).filter(r => r.day === '2026-12-28')).toHaveLength(2);
});
