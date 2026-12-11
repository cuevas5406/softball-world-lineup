BEGIN;
SELECT cron.unschedule('swl-pf-document-purge');
COMMIT;
