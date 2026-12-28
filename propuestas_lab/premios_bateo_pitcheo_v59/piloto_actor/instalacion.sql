BEGIN;
SET LOCAL lock_timeout = '5s';
-- Candidate only. Do not install in LAB or register rules without separate authorization.
CREATE ROLE swl_awards_pilot NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA swl_private TO swl_awards_pilot;

-- Internal actor only; the existing private source enforces an active AAL2 operator.
CREATE FUNCTION swl_private.v59_award_pilot_page(
  p_start date,p_period text,p_before_date timestamptz,p_before_id uuid
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $page$
BEGIN
  PERFORM swl_private.pf_backoffice_require('sponsors');
  RETURN swl_private.v59_award_pitching_page(p_start,p_period,p_before_date,p_before_id);
END
$page$;

-- This bridge cannot designate an official winner, register rules or publish batting.
-- First pilot is national only; the pre-existing publisher enforces rules and idempotency.
CREATE FUNCTION swl_private.v59_award_pilot_provisional(
  p_publication_id uuid,p_start date,p_period text,p_rules_version text,
  p_pending_count integer,p_positions jsonb
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $publish$
BEGIN
  PERFORM swl_private.pf_backoffice_require('sponsors');
  IF current_setting('transaction_isolation') NOT IN ('repeatable read','serializable') THEN
    RAISE EXCEPTION 'SWL_AWARD_PILOT_SNAPSHOT_REQUIRED' USING ERRCODE='25000';
  END IF;
  RETURN swl_private.v59_publish_award(p_publication_id,p_start,p_period,'PITCHING',
    NULL,NULL,'PROVISIONAL',p_rules_version,p_pending_count,p_positions);
END
$publish$;

REVOKE ALL ON FUNCTION swl_private.v59_award_pilot_page(date,text,timestamptz,uuid),
  swl_private.v59_award_pilot_provisional(uuid,date,text,text,integer,jsonb)
FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swl_private.v59_award_pilot_page(date,text,timestamptz,uuid),
  swl_private.v59_award_pilot_provisional(uuid,date,text,text,integer,jsonb)
TO swl_awards_pilot;
COMMIT;
