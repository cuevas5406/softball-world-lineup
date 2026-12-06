BEGIN;
SET LOCAL lock_timeout='5s';

CREATE TABLE IF NOT EXISTS swl_private.pf_link_request (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  claimant uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  team_id uuid NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
  email_hash bytea NOT NULL,
  expires_at timestamptz NOT NULL,
  UNIQUE (claimant)
);
ALTER TABLE swl_private.pf_link_request ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_link_request FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_link_request(
  p_action text, p_code text DEFAULT NULL, p_team uuid DEFAULT NULL,
  p_player uuid DEFAULT NULL, p_request uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $link$
DECLARE
  actor uuid := auth.uid();
  target_player uuid;
  target_team uuid;
  verified_email text;
  request swl_private.pf_link_request%ROWTYPE;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'PF_LINK_ACCESS' USING ERRCODE='42501'; END IF;
  -- Same lock used by the legacy claim and invitation paths.
  PERFORM pg_advisory_xact_lock(584801);
  IF p_action='request' THEN
    SELECT u.email INTO verified_email FROM auth.users u WHERE u.id=actor
      AND u.email_confirmed_at IS NOT NULL AND nullif(u.email,'') IS NOT NULL FOR SHARE;
    IF verified_email IS NULL OR coalesce(p_code,'') !~ '^SWL-[A-Z0-9]{2,24}$' THEN
      RAISE EXCEPTION 'PF_LINK_REQUEST_INVALID' USING ERRCODE='22023';
    END IF;
    IF EXISTS(SELECT FROM swl_private.player_identity i WHERE i.account_id=actor) THEN
      RETURN jsonb_build_object('state','linked');
    END IF;
    SELECT p.id,r.team_id INTO target_player,target_team FROM public.players p
      JOIN public.rosters r ON r.player_id=p.id AND r.removed_at IS NULL AND r.is_refuerzo IS FALSE
      WHERE p.universal_id=p_code AND NOT EXISTS(
        SELECT FROM swl_private.player_identity i WHERE i.player_id=p.id)
        AND 1=(SELECT count(*) FROM public.rosters rr WHERE rr.player_id=p.id
          AND rr.removed_at IS NULL AND rr.is_refuerzo IS FALSE);
    -- A public code cannot distinguish a nonexistent, reserved or already linked profile.
    IF target_player IS NOT NULL THEN
      INSERT INTO swl_private.pf_link_request(claimant,player_id,team_id,email_hash,expires_at)
      VALUES(actor,target_player,target_team,sha256(convert_to(verified_email,'UTF8')),now()+interval '24 hours')
      ON CONFLICT (claimant) DO UPDATE SET id=gen_random_uuid(),player_id=EXCLUDED.player_id,
        team_id=EXCLUDED.team_id,email_hash=EXCLUDED.email_hash,expires_at=EXCLUDED.expires_at
      WHERE pf_link_request.expires_at<=now();
    END IF;
    RETURN jsonb_build_object('state','requested');
  END IF;
  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player);
  IF p_action='status' THEN
    IF EXISTS(SELECT FROM swl_private.player_identity i WHERE i.player_id=p_player) THEN
      RETURN jsonb_build_object('state','linked');
    END IF;
    RETURN jsonb_build_object('state','review','requests',coalesce((
      SELECT jsonb_agg(jsonb_build_object('id',r.id,'email',u.email) ORDER BY expires_at)
      FROM swl_private.pf_link_request r JOIN auth.users u ON u.id=r.claimant
      WHERE r.player_id=p_player AND r.team_id=p_team AND r.expires_at>now()
        AND u.email_confirmed_at IS NOT NULL AND sha256(convert_to(u.email,'UTF8'))=r.email_hash
    ),'[]'::jsonb));
  END IF;
  IF p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
    RAISE EXCEPTION 'PF_LINK_ACTION' USING ERRCODE='22023';
  END IF;
  SELECT * INTO request FROM swl_private.pf_link_request r WHERE r.id=p_request
    AND r.player_id=p_player AND r.team_id=p_team AND r.expires_at>now() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_LINK_EXPIRED' USING ERRCODE='22023'; END IF;
  IF p_action='reject' THEN
    UPDATE swl_private.pf_link_request SET expires_at=now() WHERE id=request.id;
    RETURN jsonb_build_object('state','rejected');
  END IF;
  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player,request.claimant);
  PERFORM 1 FROM auth.users u WHERE u.id=request.claimant AND u.email_confirmed_at IS NOT NULL
    AND sha256(convert_to(u.email,'UTF8'))=request.email_hash FOR SHARE;
  IF NOT FOUND OR EXISTS(SELECT FROM swl_private.player_identity i
    WHERE i.account_id=request.claimant OR i.player_id=p_player)
    OR EXISTS(SELECT FROM swl_private.player_invitation i WHERE i.expires_at>now()
      AND (i.account_id=request.claimant OR i.player_id=p_player))
    OR EXISTS(SELECT FROM swl_private.v59_whatsapp_invitation i WHERE i.expires_at>now()
      AND (i.claimant=request.claimant OR i.player_id=p_player)) THEN
    RAISE EXCEPTION 'PF_LINK_CONFLICT' USING ERRCODE='42501';
  END IF;
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(request.claimant,p_player);
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES('claimed',actor,request.claimant,p_player,p_team);
  DELETE FROM swl_private.pf_link_request r WHERE r.player_id=p_player OR r.claimant=request.claimant;
  RETURN jsonb_build_object('state','linked');
END
$link$;
REVOKE ALL ON FUNCTION public.swl_pf_link_request(text,text,uuid,uuid,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_link_request(text,text,uuid,uuid,uuid) TO authenticated;
COMMIT;
