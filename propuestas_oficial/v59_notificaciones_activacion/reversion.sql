-- Disable SWL_OFICIAL_PUSH_ENABLED separately BEFORE executing rollback.
BEGIN;
SELECT cron.unschedule('swl-oficial-notifications-v59');
CREATE OR REPLACE FUNCTION swl_private.v59_notice_request_wake() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
BEGIN
 RETURN NULL; -- Official notifications deliberately disabled pending credentials and Edge deployment.
END $fn$;
DROP FUNCTION swl_private.swl_oficial_notice_cron();
DROP FUNCTION swl_private.swl_oficial_notice_wake();
-- Leave extensions installed and restricted; never cascade-drop shared objects.
COMMIT;
