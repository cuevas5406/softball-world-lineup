-- PF106-A: only removes the two new private read-only planners.
BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean);
DROP FUNCTION swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean);
COMMIT;
