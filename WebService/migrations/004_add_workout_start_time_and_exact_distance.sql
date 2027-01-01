-- Migration: Exact workout distances + workout start times (step 1 of 2)
-- Date: 2026-12-29
--
-- Run BEFORE deploying the web service version that goes with it. The previous version
-- keeps working against this schema: it writes whole numbers into distance and never
-- mentions start_time.
--
-- Step 2 is 005_allow_same_type_workouts_on_one_day.sql, run AFTER the deploy.

BEGIN;

-- distance was an integer, so every workout was rounded to a whole mile (0.4 miles -> 0).
-- double precision (not numeric) so node-postgres keeps returning a JS number.
ALTER TABLE public.workouts
    ALTER COLUMN distance TYPE double precision;

-- The exact moment the workout started. start_date only holds the day, which can't tell two
-- runs on one day apart. NULL = saved before this column existed; the web service fills it in
-- if the phone sends that workout again.
ALTER TABLE public.workouts
    ADD COLUMN start_time timestamp with time zone;

COMMIT;
