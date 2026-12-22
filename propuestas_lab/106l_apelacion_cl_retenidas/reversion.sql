-- PF106-L is read-only; no historical markers or tables are created.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.pf106l_plan_retained_clean(uuid,bigint,integer,integer,text,boolean)')) IS DISTINCT FROM '2934ff34c0c6398c988b59bf83d86809' THEN RAISE EXCEPTION 'PF106L_DEPENDENCY_DRIFT'; END IF;
END $guard$;
DROP FUNCTION swl_private.pf106l_plan_retained_clean(uuid,bigint,integer,integer,text,boolean);
COMMIT;
