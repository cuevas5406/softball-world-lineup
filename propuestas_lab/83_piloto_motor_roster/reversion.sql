BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_v59_record_basic_play(uuid,bigint,text);
DROP FUNCTION public.swl_v59_official_roster(uuid);
COMMIT;
