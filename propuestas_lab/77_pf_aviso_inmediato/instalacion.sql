BEGIN;
SET LOCAL lock_timeout = '5s';

-- Requires 59, pg_net and the existing LAB worker with the wake route.
DO $$ BEGIN
  IF to_regclass('swl_private.v59_notice_inbox') IS NULL
     OR to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL THEN
    RAISE EXCEPTION 'PF10_WAKE_DEPENDENCY';
  END IF;
END $$;

CREATE TABLE swl_private.v59_notice_wake (
  id uuid PRIMARY KEY,
  expires_at timestamptz NOT NULL
);
ALTER TABLE swl_private.v59_notice_wake ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_notice_wake FROM PUBLIC, anon, authenticated, service_role;
CREATE INDEX ON swl_private.v59_notice_wake (expires_at);

CREATE FUNCTION public.swl_v59_notice_redeem_wake(p_wake uuid)
RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = ''
AS $$
  WITH consumed AS (
    DELETE FROM swl_private.v59_notice_wake
    WHERE id = p_wake AND expires_at > clock_timestamp()
    RETURNING id
  )
  SELECT EXISTS (SELECT FROM consumed);
$$;
REVOKE ALL ON FUNCTION public.swl_v59_notice_redeem_wake(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_notice_redeem_wake(uuid) TO service_role;

CREATE FUNCTION swl_private.v59_notice_request_wake()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  wake uuid := gen_random_uuid();
  transaction_id text := pg_current_xact_id()::text;
BEGIN
  -- The existing scheduled worker already processes its own reminders.
  IF current_setting('swl.notice_wake_transaction', true) = transaction_id
     OR NOT EXISTS (SELECT FROM new_notices WHERE kind <> 'REMINDER') THEN
    RETURN NULL;
  END IF;

  DELETE FROM swl_private.v59_notice_wake WHERE expires_at <= clock_timestamp();
  INSERT INTO swl_private.v59_notice_wake VALUES (wake, clock_timestamp() + interval '45 seconds');
  PERFORM net.http_post(
    url := 'https://wgeziptdoabyicufnrfk.supabase.co/functions/v1/swl-fcm-dispatch?wake=1',
    headers := jsonb_build_object('content-type', 'application/json', 'authorization', 'Bearer ' || wake),
    body := '{}'::jsonb,
    timeout_milliseconds := 15000
  );
  PERFORM set_config('swl.notice_wake_transaction', transaction_id, true);
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  -- An unavailable wake-up must not roll back scoring or the inbox.
  RAISE LOG 'SWL PF10: immediate dispatch enqueue failed [%]', SQLSTATE;
  RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION swl_private.v59_notice_request_wake() FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER v59_notice_request_wake AFTER INSERT ON swl_private.v59_notice_inbox
  REFERENCING NEW TABLE AS new_notices
  FOR EACH STATEMENT EXECUTE FUNCTION swl_private.v59_notice_request_wake();

COMMIT;
