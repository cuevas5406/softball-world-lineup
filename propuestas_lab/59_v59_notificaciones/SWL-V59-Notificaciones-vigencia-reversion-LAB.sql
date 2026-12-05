BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_v59_notice_window(uuid,uuid,uuid,text,boolean);
COMMIT;
