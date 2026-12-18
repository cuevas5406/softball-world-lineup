BEGIN;
SET LOCAL lock_timeout = '5s';
ALTER FUNCTION public.swl_pf_ad_commercial_report() VOLATILE;
NOTIFY pgrst, 'reload schema';
COMMIT;
