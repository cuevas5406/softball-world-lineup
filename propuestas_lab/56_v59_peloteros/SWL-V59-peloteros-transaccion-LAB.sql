-- Propuesta para LAB wgeziptdoabyicufnrfk. Requiere autorización independiente.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = pg_catalog;

DO $preflight$
BEGIN
  IF to_regprocedure('swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)') IS NULL
    OR to_regprocedure('public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)') IS NULL
    OR to_regprocedure('public.swl_v56_edit_player_positions(uuid,uuid,text,text)') IS NULL
    OR NOT EXISTS (
      SELECT FROM pg_attribute WHERE attrelid='public.players'::regclass
        AND attname='secondary_position' AND NOT attisdropped
    ) THEN
    RAISE EXCEPTION 'SWL_PLAYER_PREREQUISITES_MISMATCH';
  END IF;
END;
$preflight$;

CREATE FUNCTION public.swl_v59_player_positions(p_team uuid DEFAULT NULL)
RETURNS TABLE(player_id uuid, primary_position text, secondary_position text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $positions$
DECLARE actor uuid := auth.uid();
BEGIN
  IF actor IS NULL OR (p_team IS NOT NULL
     AND public.swl_can_manage_roster(p_team) IS NOT TRUE) THEN
    RAISE EXCEPTION 'No tienes permiso para consultar estas posiciones.' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT p.id,p.primary_position,p.secondary_position
    FROM public.players p
    WHERE (p_team IS NULL AND EXISTS (
      SELECT FROM swl_private.player_identity i WHERE i.account_id=actor AND i.player_id=p.id
    )) OR (p_team IS NOT NULL AND EXISTS (
      SELECT FROM public.rosters r WHERE r.team_id=p_team AND r.player_id=p.id AND r.removed_at IS NULL
    ));
END;
$positions$;

CREATE TABLE swl_private.v59_whatsapp_invitation (
  player_id uuid PRIMARY KEY REFERENCES public.players(id),
  team_id uuid NOT NULL REFERENCES public.teams(id),
  issuer uuid NOT NULL REFERENCES auth.users(id),
  token_hash bytea NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  claimant uuid REFERENCES auth.users(id),
  challenge_hash bytea,
  CHECK ((claimant IS NULL) = (challenge_hash IS NULL)),
  CHECK (claimant IS DISTINCT FROM issuer)
);
ALTER TABLE swl_private.v59_whatsapp_invitation ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_whatsapp_invitation FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_whatsapp_invitation(
  p_action text, p_team uuid DEFAULT NULL, p_player uuid DEFAULT NULL, p_secret text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $invite$
DECLARE
  actor uuid := auth.uid();
  invite swl_private.v59_whatsapp_invitation%ROWTYPE;
  secret text;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'Inicia sesión.' USING ERRCODE='42501'; END IF;
  IF p_action IS NULL OR p_action NOT IN ('status','issue','revoke','request','approve') THEN
    RAISE EXCEPTION 'Acción inválida.' USING ERRCODE='22023';
  END IF;

  -- Mismo cerrojo que los canjes existentes por correo y código SWL.
  PERFORM pg_advisory_xact_lock(584801);
  IF p_action='request' THEN
    IF coalesce(p_secret,'') !~ '^[a-f0-9]{64}$' THEN
      RAISE EXCEPTION 'Invitación inválida o vencida.';
    END IF;
    SELECT * INTO invite FROM swl_private.v59_whatsapp_invitation i
    WHERE i.token_hash=sha256(convert_to(p_secret,'UTF8')) AND i.expires_at>now()
      AND i.claimant IS NULL FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Invitación inválida, vencida o ya utilizada.'; END IF;
    PERFORM 1 FROM auth.users u WHERE u.id=actor AND u.email_confirmed_at IS NOT NULL
      AND nullif(u.email,'') IS NOT NULL FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Confirma el correo de tu cuenta antes de continuar.'; END IF;
    PERFORM swl_private.v58_check_link_issuer(invite.issuer,invite.team_id,invite.player_id,actor);
    IF EXISTS (SELECT FROM swl_private.player_identity i
      WHERE i.account_id=actor OR i.player_id=invite.player_id) THEN
      RAISE EXCEPTION 'La cuenta o la ficha ya está vinculada.';
    END IF;
    secret := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
    UPDATE swl_private.v59_whatsapp_invitation SET claimant=actor,
      challenge_hash=sha256(convert_to(secret,'UTF8')) WHERE player_id=invite.player_id;
    RETURN jsonb_build_object('state','review','challenge',secret);
  END IF;

  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player);
  IF EXISTS (SELECT FROM swl_private.player_identity i WHERE i.player_id=p_player) THEN
    IF p_action='status' THEN RETURN jsonb_build_object('state','linked'); END IF;
    RAISE EXCEPTION 'La ficha ya está vinculada.';
  END IF;
  SELECT * INTO invite FROM swl_private.v59_whatsapp_invitation i WHERE i.player_id=p_player FOR UPDATE;
  IF invite.expires_at>now() AND (invite.team_id IS DISTINCT FROM p_team OR invite.issuer IS DISTINCT FROM actor) THEN
    RAISE EXCEPTION 'La invitación vigente debe gestionarla su emisor.' USING ERRCODE='42501';
  END IF;
  IF p_action='status' THEN
    RETURN jsonb_build_object('state',CASE WHEN invite.expires_at>now() THEN
      CASE WHEN invite.claimant IS NULL THEN 'pending' ELSE 'review' END ELSE 'unlinked' END);
  ELSIF p_action='revoke' THEN
    DELETE FROM swl_private.v59_whatsapp_invitation WHERE player_id=p_player;
    RETURN jsonb_build_object('state','unlinked');
  ELSIF p_action='issue' THEN
    secret := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
    INSERT INTO swl_private.v59_whatsapp_invitation(player_id,team_id,issuer,token_hash,expires_at)
      VALUES(p_player,p_team,actor,sha256(convert_to(secret,'UTF8')),now()+interval '24 hours')
      ON CONFLICT (player_id) DO UPDATE SET team_id=EXCLUDED.team_id,
        issuer=EXCLUDED.issuer,token_hash=EXCLUDED.token_hash,expires_at=EXCLUDED.expires_at,
        claimant=NULL,challenge_hash=NULL;
    RETURN jsonb_build_object('state','pending','token',secret);
  END IF;

  IF invite.player_id IS NULL OR invite.expires_at<=now() OR invite.claimant IS NULL
    OR coalesce(p_secret,'') !~ '^[a-f0-9]{64}$'
    OR invite.challenge_hash IS DISTINCT FROM sha256(convert_to(p_secret,'UTF8')) THEN
    RAISE EXCEPTION 'Código de confirmación inválido o vencido.';
  END IF;
  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player,invite.claimant);
  PERFORM 1 FROM auth.users u WHERE u.id=invite.claimant AND u.email_confirmed_at IS NOT NULL
    AND nullif(u.email,'') IS NOT NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'El destinatario debe verificar su cuenta.'; END IF;
  IF EXISTS (SELECT FROM swl_private.player_identity i WHERE i.account_id=invite.claimant OR i.player_id=p_player)
    OR EXISTS (SELECT FROM swl_private.player_invitation i
      WHERE i.expires_at>now() AND (i.account_id=invite.claimant OR i.player_id=p_player)) THEN
    RAISE EXCEPTION 'Existe una vinculación o una invitación por correo vigente. Revisa la ficha antes de continuar.';
  END IF;
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(invite.claimant,p_player);
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES('claimed',actor,invite.claimant,p_player,p_team);
  DELETE FROM swl_private.v59_whatsapp_invitation WHERE player_id=p_player;
  RETURN jsonb_build_object('state','linked');
END;
$invite$;

REVOKE ALL ON FUNCTION public.swl_v59_player_positions(uuid),
  public.swl_v59_whatsapp_invitation(text,uuid,uuid,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_positions(uuid),
  public.swl_v59_whatsapp_invitation(text,uuid,uuid,text) TO authenticated;
COMMIT;
