-- Only the public facade is removed. Private audit/undo and projection remain.
BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_v59_apply_sf_to_ab_appeal(uuid,bigint,integer,integer,text,boolean,boolean,boolean);
COMMIT;
