BEGIN;
SET LOCAL lock_timeout='5s';

ALTER TABLE swl_private.pf_stadium ADD COLUMN photo_url text
  CHECK(photo_url IS NULL OR (char_length(photo_url)<=500 AND photo_url ~ '^https://[A-Za-z0-9.-]+/[^[:space:]?#]+$'));

CREATE TABLE swl_private.pf_challenge_stadium (
  challenge_id uuid PRIMARY KEY REFERENCES public.swl_v56_challenges(id),
  stadium_id uuid NOT NULL REFERENCES swl_private.pf_stadium(id)
);
ALTER TABLE swl_private.pf_challenge_stadium ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_challenge_stadium FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE swl_private.pf_stadium_review (
  stadium_id uuid NOT NULL REFERENCES swl_private.pf_stadium(id),
  operator_reference text NOT NULL CHECK(char_length(operator_reference) BETWEEN 4 AND 120),
  approved boolean NOT NULL,
  reviewed_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE swl_private.pf_stadium_review ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_stadium_review FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_send_challenge_at_stadium(
  p_home_team_id uuid,p_away_team_id uuid,p_external_team_name text,
  p_scheduled_at timestamptz,p_stadium_id uuid
) RETURNS public.swl_v56_challenges
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $send$
DECLARE
  stadium swl_private.pf_stadium%ROWTYPE;
  challenge public.swl_v56_challenges%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_home_team_id) IS NOT TRUE THEN
    RAISE EXCEPTION 'PF_STADIUM_ACCESS' USING ERRCODE='42501';
  END IF;
  SELECT * INTO stadium FROM swl_private.pf_stadium s
  WHERE s.id=p_stadium_id AND s.approved FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Selecciona un estadio aprobado.' USING ERRCODE='22023'; END IF;

  challenge := public.swl_v56_send_challenge(
    p_home_team_id,p_away_team_id,p_external_team_name,p_scheduled_at,stadium.name);
  INSERT INTO swl_private.pf_challenge_stadium(challenge_id,stadium_id)
    VALUES(challenge.id,stadium.id);
  RETURN challenge;
END
$send$;

CREATE FUNCTION public.swl_pf_game_stadium(p_game_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $read$
 SELECT jsonb_build_object('name',s.name,'address',s.address,
   'latitude',s.latitude,'longitude',s.longitude,'photo_url',s.photo_url)
 FROM public.swl_live_games g
 JOIN public.swl_v56_challenges c ON c.game_id=g.id
 JOIN swl_private.pf_challenge_stadium l ON l.challenge_id=c.id
 JOIN swl_private.pf_stadium s ON s.id=l.stadium_id AND s.approved
 WHERE auth.uid() IS NOT NULL AND g.id=p_game_id
   AND (g.status IN ('IN_PROGRESS','FINAL','OFFICIAL','CANCELLED')
        OR (g.status='SCHEDULED' AND c.status='ACCEPTED'))
 ORDER BY c.id LIMIT 1
$read$;

CREATE FUNCTION public.swl_pf_review_stadium(
  p_stadium_id uuid,p_approved boolean,p_operator_reference text,p_photo_url text DEFAULT NULL
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $review$
BEGIN
  UPDATE swl_private.pf_stadium SET approved=p_approved,photo_url=p_photo_url WHERE id=p_stadium_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_STADIUM_NOT_FOUND' USING ERRCODE='22023'; END IF;
  INSERT INTO swl_private.pf_stadium_review(stadium_id,operator_reference,approved)
  VALUES(p_stadium_id,btrim(p_operator_reference),p_approved);
END
$review$;
REVOKE ALL ON FUNCTION public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid),
  public.swl_pf_game_stadium(uuid), public.swl_pf_review_stadium(uuid,boolean,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid),
  public.swl_pf_game_stadium(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swl_pf_review_stadium(uuid,boolean,text,text) TO service_role;
COMMIT;
