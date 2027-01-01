-- Rollback for 005_allow_same_type_workouts_on_one_day.sql
--
-- Only needed to go back to a web service version from before 004/005. Run it BEFORE
-- redeploying that version. The current version also works against the resulting schema, it
-- just goes back to one workout per type and day.
--
-- The old key can't hold a second workout of the same type on one day, so those rows move to
-- workouts_removed_by_rollback instead of being deleted for good. 004 needs no rollback: the
-- old version works with exact distances and the extra start_time column.

BEGIN;

CREATE TABLE public.workouts_removed_by_rollback AS
SELECT w.*
FROM public.workouts w
JOIN (
    SELECT workout_id,
           row_number() OVER (PARTITION BY user_id, start_date, workout_type ORDER BY start_time NULLS FIRST, workout_id) AS position
    FROM public.workouts
) ranked ON ranked.workout_id = w.workout_id
WHERE ranked.position > 1;

DELETE FROM public.workouts
WHERE workout_id IN (SELECT workout_id FROM public.workouts_removed_by_rollback);

DROP INDEX public.workouts_user_start_time_type_key;
DROP INDEX public.idx_workouts_user_date;

-- Dropping the column also drops the primary key built on it.
ALTER TABLE public.workouts
    DROP COLUMN workout_id;

ALTER TABLE public.workouts
    ADD CONSTRAINT workouts_pkey PRIMARY KEY (user_id, start_date, workout_type);

COMMIT;
