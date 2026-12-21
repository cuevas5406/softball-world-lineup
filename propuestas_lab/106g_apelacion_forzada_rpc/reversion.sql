BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_v59_apply_force_fc_appeal(uuid,bigint,integer,integer,boolean,boolean,boolean);
COMMIT;
