BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_v59_backoffice_monthly_batting(date,text,text);
COMMIT;
