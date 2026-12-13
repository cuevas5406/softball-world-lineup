BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_pf_backoffice_my_audit();
COMMIT;
