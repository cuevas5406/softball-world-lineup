BEGIN;
SET LOCAL lock_timeout='5s';
DO $guard$
DECLARE rpc regprocedure := 'public.swl_pf_external_challenge(text,uuid,uuid,text)'::regprocedure;
BEGIN
  IF (SELECT prosrc FROM pg_proc WHERE oid=rpc)
     IS DISTINCT FROM $expected$
DECLARE
  c public.swl_v56_challenges%ROWTYPE;
  i swl_private.pf_external_invite%ROWTYPE;
  invite_id uuid;
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE
  THEN RAISE EXCEPTION 'PF_EXTERNAL_ACCESS' USING ERRCODE='42501'; END IF;
  IF p_action='request' THEN
    SELECT challenge_id INTO invite_id FROM swl_private.pf_external_invite
      WHERE code=upper(btrim(p_code));
  ELSE
    invite_id := p_challenge;
  END IF;
  SELECT * INTO c FROM public.swl_v56_challenges WHERE id=invite_id FOR UPDATE;
  IF NOT FOUND OR c.status<>'EXTERNAL' OR c.game_id IS NOT NULL OR (c.scheduled_at IS NULL OR c.scheduled_at<=clock_timestamp())
  THEN RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023'; END IF;
  IF p_action='request' THEN
    IF c.home_team_id=p_team THEN RAISE EXCEPTION 'PF_EXTERNAL_SELF' USING ERRCODE='22023'; END IF;
    UPDATE swl_private.pf_external_invite SET requested_team_id=p_team
      WHERE challenge_id=c.id AND approved_at IS NULL
        AND code=upper(btrim(p_code))
        AND (requested_team_id IS NULL OR requested_team_id=p_team);
    IF NOT FOUND THEN RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023'; END IF;
    RETURN '{"submitted":true}'::jsonb;
  END IF;
  IF c.home_team_id<>p_team THEN RAISE EXCEPTION 'PF_EXTERNAL_ACCESS' USING ERRCODE='42501'; END IF;

  IF p_action='invite' THEN
    INSERT INTO swl_private.pf_external_invite(challenge_id) VALUES(c.id)
      ON CONFLICT(challenge_id) DO NOTHING;
  END IF;
  SELECT * INTO i FROM swl_private.pf_external_invite WHERE challenge_id=c.id FOR UPDATE;
  IF p_action IN ('approve','reject') AND
      (i.code IS NULL OR i.code IS DISTINCT FROM upper(btrim(p_code))) THEN
    RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023';
  END IF;
  IF p_action='invite' THEN
    RETURN jsonb_build_object('code',i.code,
      'rival',(SELECT name FROM public.teams WHERE id=i.requested_team_id));
  ELSIF p_action='approve' AND i.requested_team_id IS NOT NULL AND i.approved_at IS NULL THEN
    UPDATE public.swl_v56_challenges SET away_team_id=i.requested_team_id,
      external_team_name=NULL,status='SENT' WHERE id=c.id;
    UPDATE swl_private.pf_external_invite SET approved_at=now() WHERE challenge_id=c.id;
    RETURN '{"approved":true}'::jsonb;
  ELSIF p_action='reject' AND i.requested_team_id IS NOT NULL AND i.approved_at IS NULL THEN
    UPDATE swl_private.pf_external_invite SET requested_team_id=NULL,
      code='SWL-'||upper(replace(gen_random_uuid()::text,'-','')) WHERE challenge_id=c.id;
    RETURN '{"rejected":true}'::jsonb;
  END IF;
  RAISE EXCEPTION 'PF_EXTERNAL_ACTION' USING ERRCODE='22023';
END
$expected$
  THEN RAISE EXCEPTION 'PF90_CONTRATO_DIFERENTE'; END IF;
END
$guard$;
ALTER TABLE swl_private.pf_external_invite ADD COLUMN IF NOT EXISTS code_expires_at timestamptz;
CREATE TABLE IF NOT EXISTS swl_private.pf90_reserved (
  code text PRIMARY KEY CHECK (code ~ '^SWL-[0-9]{6}$')
);
CREATE TABLE IF NOT EXISTS swl_private.pf90_attempts (
  subject_kind char(1) NOT NULL, subject_id uuid NOT NULL,
  window_start timestamptz NOT NULL, attempts int NOT NULL,
  PRIMARY KEY(subject_kind,subject_id)
);
ALTER TABLE swl_private.pf90_reserved ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf90_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf90_reserved,swl_private.pf90_attempts FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf90_issue() RETURNS text LANGUAGE plpgsql SET search_path='' AS $issue$
DECLARE raw bigint; candidate text;
BEGIN
  FOR attempt IN 1..64 LOOP
    raw := ('x'||left(replace(gen_random_uuid()::text,'-',''),8))::bit(32)::bigint;
    IF raw>=4294000000 THEN CONTINUE; END IF;
    candidate := 'SWL-'||lpad((raw%1000000)::text,6,'0');
    INSERT INTO swl_private.pf90_reserved(code) VALUES(candidate) ON CONFLICT DO NOTHING;
    IF FOUND THEN RETURN candidate; END IF;
  END LOOP;
  RAISE EXCEPTION 'PF_EXTERNAL_CODE_UNAVAILABLE' USING ERRCODE='55000';
END;
$issue$;

CREATE FUNCTION swl_private.pf90_attempt(actor uuid, team uuid)
RETURNS boolean LANGUAGE plpgsql SET search_path='' AS $attempt$
DECLARE at_time timestamptz := clock_timestamp(); n int; allowed boolean := true;
        kind char(1); subject uuid;
BEGIN
  FOR kind,subject IN SELECT 'A'::char(1),actor UNION ALL SELECT 'T'::char(1),team LOOP
    INSERT INTO swl_private.pf90_attempts AS a VALUES(kind,subject,at_time,1)
    ON CONFLICT(subject_kind,subject_id) DO UPDATE SET
      window_start=CASE WHEN a.window_start<=at_time-interval '15 minutes' THEN at_time ELSE a.window_start END,
      attempts=CASE WHEN a.window_start<=at_time-interval '15 minutes' THEN 1 ELSE least(a.attempts+1,20) END
    RETURNING attempts INTO n;
    allowed:=allowed AND n<=CASE WHEN kind='A' THEN 8 ELSE 15 END;
  END LOOP;
  RETURN allowed;
END;
$attempt$;
REVOKE ALL ON FUNCTION swl_private.pf90_issue(),swl_private.pf90_attempt(uuid,uuid)
FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.swl_pf_external_challenge(
  p_action text,p_team uuid,p_challenge uuid DEFAULT NULL,p_code text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $external$
DECLARE
  c public.swl_v56_challenges%ROWTYPE;
  i swl_private.pf_external_invite%ROWTYPE;
  invite_id uuid;
  short_request boolean := p_action='request' AND upper(btrim(p_code)) ~ '^SWL-[0-9]{6}$';
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE
  THEN RAISE EXCEPTION 'PF_EXTERNAL_ACCESS' USING ERRCODE='42501'; END IF;
  IF short_request AND NOT swl_private.pf90_attempt(auth.uid(),p_team) THEN
    RETURN '{"submitted":false}'::jsonb;
  END IF;
  BEGIN
  IF p_action='request' THEN
    SELECT challenge_id INTO invite_id FROM swl_private.pf_external_invite
      WHERE code=upper(btrim(p_code))
        AND (NOT short_request OR code_expires_at>clock_timestamp());
  ELSE
    invite_id := p_challenge;
  END IF;
  SELECT * INTO c FROM public.swl_v56_challenges WHERE id=invite_id FOR UPDATE;
  IF NOT FOUND OR c.status<>'EXTERNAL' OR c.game_id IS NOT NULL OR (c.scheduled_at IS NULL OR c.scheduled_at<=clock_timestamp())
  THEN RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023'; END IF;
  IF p_action='request' THEN
    IF c.home_team_id=p_team THEN RAISE EXCEPTION 'PF_EXTERNAL_SELF' USING ERRCODE='22023'; END IF;
    UPDATE swl_private.pf_external_invite SET requested_team_id=p_team
      WHERE challenge_id=c.id AND approved_at IS NULL
        AND code=upper(btrim(p_code))
        AND (NOT short_request OR code_expires_at>clock_timestamp())
        AND (requested_team_id IS NULL OR requested_team_id=p_team);
    IF NOT FOUND THEN RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023'; END IF;
    RETURN '{"submitted":true}'::jsonb;
  END IF;
  IF c.home_team_id<>p_team THEN RAISE EXCEPTION 'PF_EXTERNAL_ACCESS' USING ERRCODE='42501'; END IF;

  IF p_action='invite' THEN
    INSERT INTO swl_private.pf_external_invite(challenge_id,code,code_expires_at)
    SELECT c.id, swl_private.pf90_issue(), clock_timestamp()+interval '24 hours'
    WHERE NOT EXISTS (SELECT FROM swl_private.pf_external_invite WHERE challenge_id=c.id);
    UPDATE swl_private.pf_external_invite
      SET code=swl_private.pf90_issue(),code_expires_at=clock_timestamp()+interval '24 hours'
      WHERE challenge_id=c.id AND requested_team_id IS NULL
        AND code_expires_at<=clock_timestamp();
  END IF;
  SELECT * INTO i FROM swl_private.pf_external_invite WHERE challenge_id=c.id FOR UPDATE;
  IF p_action IN ('approve','reject') AND
      (i.code IS NULL OR i.code IS DISTINCT FROM upper(btrim(p_code))) THEN
    RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023';
  END IF;
  IF p_action='invite' THEN
    RETURN jsonb_build_object('code',i.code,
      'rival',(SELECT name FROM public.teams WHERE id=i.requested_team_id));
  ELSIF p_action='approve' AND i.requested_team_id IS NOT NULL AND i.approved_at IS NULL THEN
    UPDATE public.swl_v56_challenges SET away_team_id=i.requested_team_id,
      external_team_name=NULL,status='SENT' WHERE id=c.id;
    UPDATE swl_private.pf_external_invite SET approved_at=now() WHERE challenge_id=c.id;
    RETURN '{"approved":true}'::jsonb;
  ELSIF p_action='reject' AND i.requested_team_id IS NOT NULL AND i.approved_at IS NULL THEN
    UPDATE swl_private.pf_external_invite SET requested_team_id=NULL,
      code=swl_private.pf90_issue(),code_expires_at=clock_timestamp()+interval '24 hours'
      WHERE challenge_id=c.id;
    RETURN '{"rejected":true}'::jsonb;
  END IF;
  RAISE EXCEPTION 'PF_EXTERNAL_ACTION' USING ERRCODE='22023';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF short_request THEN RETURN '{"submitted":false}'::jsonb; END IF;
    RAISE;
  END;
END
$external$;
COMMIT;
