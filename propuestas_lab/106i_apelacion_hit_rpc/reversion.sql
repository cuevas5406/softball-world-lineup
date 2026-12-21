BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_v59_apply_hit_to_fc_appeal(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean);
DROP FUNCTION public.swl_v59_undo_hit_to_fc_appeal(uuid,bigint);
COMMIT;
