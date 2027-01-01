-- Migration: Allow several workouts of the same type on one day (step 2 of 2)
-- Date: 2026-12-29
--
-- Run AFTER the web service version that writes workouts.start_time is live. The version
-- before it can't save workouts against this schema, because its insert relies on the
-- (user_id, start_date, workout_type) key that is dropped here.
--
-- To undo: rollback/005_allow_same_type_workouts_on_one_day.sql

BEGIN;

-- The old key allowed one workout per user, day and type, so a second run was dropped.
ALTER TABLE public.workouts
    DROP CONSTRAINT workouts_pkey;

ALTER TABLE public.workouts
    ADD COLUMN workout_id bigint GENERATED ALWAYS AS IDENTITY,
    ADD CONSTRAINT workouts_pkey PRIMARY KEY (workout_id);

-- The same workout sent twice is still saved once. Rows with a NULL start_time (saved before
-- step 1) don't conflict with each other here.
CREATE UNIQUE INDEX workouts_user_start_time_type_key ON public.workouts USING btree (user_id, start_time, workout_type);

-- Standings read workouts by user and day, which the old key's index used to serve.
CREATE INDEX idx_workouts_user_date ON public.workouts USING btree (user_id, start_date);

COMMIT;
