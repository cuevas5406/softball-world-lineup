-- Candidata de remediación PF-18: NO AUTORIZADA PARA LAB.
-- Conserva el contrato y la longitud del código. Revalida el código tras bloquear el reto.
-- La caducidad se comprueba con el reloj efectivo, no con el inicio de la transacción.
BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE swl_private.pf_external_invite (
  challenge_id uuid PRIMARY KEY REFERENCES public.swl_v56_challenges(id),
  code text NOT NULL UNIQUE DEFAULT ('SWL-'||upper(replace(gen_random_uuid()::text,'-',''))),
  requested_team_id uuid REFERENCES public.teams(id),
  prepared_lineup jsonb,
  approved_at timestamptz
);
ALTER TABLE swl_private.pf_external_invite ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_external_invite FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_external_challenge(
  p_action text,p_team uuid,p_challenge uuid DEFAULT NULL,p_code text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $external$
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
$external$;
REVOKE ALL ON FUNCTION public.swl_pf_external_challenge(text,uuid,uuid,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_external_challenge(text,uuid,uuid,text) TO authenticated;
CREATE FUNCTION public.swl_pf_external_lineup(
  p_team uuid,p_challenge uuid DEFAULT NULL,p_game uuid DEFAULT NULL,p_draft jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $draft$
DECLARE
  c public.swl_v56_challenges%ROWTYPE;
  snapshot jsonb;
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE
    OR (p_challenge IS NULL)=(p_game IS NULL)
  THEN RAISE EXCEPTION 'PF_EXTERNAL_ACCESS' USING ERRCODE='42501'; END IF;
  SELECT * INTO c FROM public.swl_v56_challenges h WHERE h.home_team_id=p_team
    AND ((p_challenge IS NOT NULL AND h.id=p_challenge) OR
         (p_game IS NOT NULL AND h.game_id=p_game)) FOR UPDATE;
  IF NOT FOUND OR c.status NOT IN ('EXTERNAL','SENT','ACCEPTED') THEN RETURN NULL; END IF;
  IF p_draft IS NOT NULL THEN
    IF c.status<>'EXTERNAL' OR c.game_id IS NOT NULL OR (c.scheduled_at IS NULL OR c.scheduled_at<=clock_timestamp())
    THEN RAISE EXCEPTION 'PF_EXTERNAL_UNAVAILABLE' USING ERRCODE='22023'; END IF;
    snapshot := swl_private.v59_lineup_template_snapshot(p_team,p_draft);
    INSERT INTO swl_private.pf_external_invite(challenge_id,prepared_lineup)
      VALUES(c.id,snapshot)
      ON CONFLICT(challenge_id) DO UPDATE SET prepared_lineup=EXCLUDED.prepared_lineup;
  ELSE
    SELECT prepared_lineup INTO snapshot FROM swl_private.pf_external_invite WHERE challenge_id=c.id;
  END IF;
  RETURN snapshot;
END
$draft$;
REVOKE ALL ON FUNCTION public.swl_pf_external_lineup(uuid,uuid,uuid,jsonb)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_external_lineup(uuid,uuid,uuid,jsonb) TO authenticated;
COMMIT;
