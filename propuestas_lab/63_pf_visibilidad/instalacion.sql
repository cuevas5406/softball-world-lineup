BEGIN;
SET LOCAL lock_timeout='5s';

CREATE TABLE IF NOT EXISTS swl_private.pf_publication_audit (
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE RESTRICT,
  actor_id uuid NOT NULL,
  team_id uuid,
  action text NOT NULL CHECK(action IN ('authorize','withdraw')),
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE swl_private.pf_publication_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_publication_audit FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_publication(
  p_action text, p_player uuid, p_team uuid DEFAULT NULL,
  p_adult_verified boolean DEFAULT false, p_consent_verified boolean DEFAULT false,
  p_reference text DEFAULT NULL
) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $publication$
DECLARE
  actor uuid := auth.uid();
  own_profile boolean;
  recorded_authorization swl_private.v59_fan_adult_authorization%ROWTYPE;
BEGIN
  IF actor IS NULL OR p_player IS NULL THEN
    RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501';
  END IF;
  PERFORM 1 FROM public.players p WHERE p.id=p_player FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501'; END IF;
  SELECT EXISTS(SELECT FROM swl_private.player_identity i
    WHERE i.player_id=p_player AND i.account_id=actor) INTO own_profile;
  IF NOT own_profile THEN
    IF NOT coalesce(public.swl_can_manage_roster(p_team),false) THEN
      RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501';
    END IF;
    PERFORM 1 FROM public.rosters r WHERE r.player_id=p_player AND r.team_id=p_team
      AND r.removed_at IS NULL AND r.is_refuerzo IS FALSE FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501'; END IF;
  END IF;
  SELECT * INTO recorded_authorization FROM swl_private.v59_fan_adult_authorization a
    WHERE a.player_id=p_player FOR UPDATE;
  IF p_action='status' THEN
    RETURN CASE WHEN recorded_authorization.revoked_at IS NOT NULL THEN 'withdrawn'
      WHEN swl_private.v59_fan_can_list(p_player) THEN 'public'
      WHEN recorded_authorization.player_id IS NOT NULL THEN 'hidden' ELSE 'pending' END;
  ELSIF p_action='authorize' THEN
    IF recorded_authorization.revoked_at IS NOT NULL OR EXISTS(
      SELECT FROM swl_private.v59_public_player v WHERE v.player_id=p_player AND NOT v.listed
    ) THEN
      RAISE EXCEPTION 'PF_PUBLICATION_WITHDRAWN' USING ERRCODE='42501';
    END IF;
    IF recorded_authorization.player_id IS NOT NULL THEN RETURN 'public'; END IF;
    IF p_adult_verified IS NOT TRUE OR p_consent_verified IS NOT TRUE OR
       coalesce(p_reference,'') !~ '^AUT-[A-Z2-9]{8,24}$' THEN
      RAISE EXCEPTION 'PF_PUBLICATION_EVIDENCE' USING ERRCODE='22023';
    END IF;
    INSERT INTO swl_private.v59_fan_adult_authorization(player_id,evidence_ref)
      VALUES(p_player,p_reference);
  ELSIF p_action='withdraw' THEN
    IF recorded_authorization.player_id IS NULL THEN RETURN 'pending'; END IF;
    IF recorded_authorization.revoked_at IS NOT NULL THEN RETURN 'withdrawn'; END IF;
    UPDATE swl_private.v59_fan_adult_authorization
      SET revoked_at=now() WHERE player_id=p_player;
  ELSE
    RAISE EXCEPTION 'PF_PUBLICATION_ACTION' USING ERRCODE='22023';
  END IF;
  INSERT INTO swl_private.pf_publication_audit(player_id,actor_id,team_id,action)
    VALUES(p_player,actor,CASE WHEN own_profile THEN NULL ELSE p_team END,p_action);
  RETURN CASE WHEN p_action='withdraw' THEN 'withdrawn' ELSE 'public' END;
END
$publication$;
REVOKE ALL ON FUNCTION public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)
  TO authenticated;
COMMIT;
