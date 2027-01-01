-- SWL V5.9 OFICIAL only: epqyabaegmyjtwqezvbc. Reviewed activation; no LAB.
-- Requires explicit architect approval. No private credential occurs in this file.
BEGIN;
DO $guard$
BEGIN
 IF to_regclass('swl_private.v59_notice_wake') IS NULL
 OR to_regprocedure('swl_private.v59_notice_request_wake()') IS NULL
 OR to_regprocedure('public.swl_v59_notice_tick()') IS NULL
 OR to_regprocedure('public.swl_v59_notice_redeem_wake(uuid)') IS NULL THEN
   RAISE EXCEPTION 'SWL baseline missing';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_extension WHERE extname IN ('pg_net','pg_cron')) THEN
   RAISE EXCEPTION 'SWL expected neither extension installed; review before retry';
 END IF;
END $guard$;
CREATE EXTENSION pg_net WITH SCHEMA extensions;
CREATE EXTENSION pg_cron WITH SCHEMA pg_catalog;
GRANT USAGE ON SCHEMA cron TO postgres;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA cron TO postgres;
-- Queue headers include ephemeral one-use wake credentials. No client access.
REVOKE ALL ON SCHEMA net FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON ALL TABLES IN SCHEMA net FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA net FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA net FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON SCHEMA cron FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION swl_private.swl_oficial_notice_wake() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
DECLARE wake_id uuid := pg_catalog.gen_random_uuid();
BEGIN
 INSERT INTO swl_private.v59_notice_wake(id,expires_at)
 VALUES(wake_id,pg_catalog.clock_timestamp()+interval '2 minutes');
 PERFORM net.http_post(
   url := 'https://epqyabaegmyjtwqezvbc.supabase.co/functions/v1/swl-fcm-dispatch?wake=1',
   headers := pg_catalog.jsonb_build_object('Authorization','Bearer '||wake_id::text,'Content-Type','application/json'),
   body := '{}'::jsonb, timeout_milliseconds := 15000);
END $fn$;
REVOKE ALL ON FUNCTION swl_private.swl_oficial_notice_wake() FROM PUBLIC, anon, authenticated, service_role;
CREATE OR REPLACE FUNCTION swl_private.v59_notice_request_wake() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
BEGIN
 IF EXISTS(SELECT 1 FROM new_notices) THEN
   BEGIN
     PERFORM swl_private.swl_oficial_notice_wake();
   EXCEPTION WHEN OTHERS THEN
     -- Do not fail game/inbox writes if network queue is unavailable; cron retries.
     RAISE WARNING 'SWL wake enqueue failed; fallback scheduled';
   END;
 END IF;
 RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION swl_private.v59_notice_request_wake() FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION swl_private.swl_oficial_notice_cron() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $fn$
BEGIN
 DELETE FROM swl_private.v59_notice_wake WHERE expires_at <= pg_catalog.clock_timestamp();
 PERFORM public.swl_v59_notice_tick();
 PERFORM swl_private.swl_oficial_notice_wake();
END $fn$;
REVOKE ALL ON FUNCTION swl_private.swl_oficial_notice_cron() FROM PUBLIC, anon, authenticated, service_role;
SELECT cron.schedule('swl-oficial-notifications-v59','* * * * *','SELECT swl_private.swl_oficial_notice_cron()');
DO $assert$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM cron.job WHERE jobname='swl-oficial-notifications-v59' AND active AND schedule='* * * * *') THEN RAISE EXCEPTION 'cron missing'; END IF;
 IF has_schema_privilege('anon','net','USAGE') OR has_schema_privilege('authenticated','net','USAGE')
 OR has_function_privilege('anon','swl_private.swl_oficial_notice_wake()','EXECUTE')
 OR has_function_privilege('authenticated','swl_private.swl_oficial_notice_cron()','EXECUTE') THEN RAISE EXCEPTION 'unsafe ACL'; END IF;
END $assert$;
COMMIT;
