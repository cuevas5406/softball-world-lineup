-- Requires separate authorization to enable deletion on eligible rows.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $$
BEGIN
  IF current_user <> 'postgres' OR EXISTS
      (SELECT FROM cron.job WHERE jobname='swl-pf-document-purge') THEN
    RAISE EXCEPTION 'PF_DOCUMENT_PURGE_SCHEDULER_PRECONDITION';
  END IF;
  PERFORM cron.schedule('swl-pf-document-purge','*/5 * * * *',
    'SELECT swl_private.pf_purge_documents()');
END $$;
COMMIT;
