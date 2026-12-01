BEGIN;
CREATE FUNCTION public.swl_v58_claim_player_code(p_code text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  invite swl_private.player_invitation%ROWTYPE;
BEGIN
  IF actor IS NULL OR coalesce(p_code,'') !~ '^SWL-[0-9]{4,}$' THEN
    RAISE EXCEPTION 'No hay autorización vigente para ese código.' USING ERRCODE='42501';
  END IF;
  PERFORM pg_advisory_xact_lock(584801);
  SELECT i.* INTO invite FROM swl_private.player_invitation i
    JOIN public.players p ON p.id=i.player_id
    WHERE i.account_id=actor AND i.expires_at>now() AND p.universal_id=p_code
    FOR UPDATE OF i;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No hay autorización vigente para ese código.' USING ERRCODE='42501';
  END IF;
  PERFORM 1 FROM auth.users u WHERE u.id=actor AND u.email_confirmed_at IS NOT NULL
    AND (invite.verified_email IS NULL OR lower(u.email)=invite.verified_email) FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No hay autorización vigente para ese código.' USING ERRCODE='42501';
  END IF;
  IF invite.issued_by IS NOT NULL THEN
    PERFORM swl_private.v58_check_link_issuer(invite.issued_by,invite.issued_team,invite.player_id,actor);
  END IF;
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(actor,invite.player_id);
  DELETE FROM swl_private.player_invitation WHERE account_id=actor AND player_id=invite.player_id;
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES ('claimed',actor,actor,invite.player_id,invite.issued_team);
END $$;

CREATE FUNCTION public.swl_v58_register_my_player(
  p_team uuid, p_first text, p_last text, p_jersey text,
  p_primary text, p_secondary text, p_photo text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  registration jsonb;
  v_player uuid;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'Inicia sesión.' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(584801);
  PERFORM 1 FROM auth.users u WHERE u.id=actor AND u.email_confirmed_at IS NOT NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Confirma tu correo primero.' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.team_admins a WHERE a.user_id=actor AND a.team_id=p_team AND a.status='active' FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere administración activa del equipo.' USING ERRCODE='42501'; END IF;
  IF EXISTS (SELECT FROM swl_private.player_identity WHERE account_id=actor)
    OR EXISTS (SELECT FROM swl_private.player_invitation WHERE account_id=actor AND expires_at>now()) THEN
    RAISE EXCEPTION 'Tu cuenta ya tiene una ficha vinculada o una autorización pendiente.';
  END IF;
  registration := public.swl_v56_register_player_positions(
    p_team,p_first,p_last,p_jersey,p_primary,nullif(p_secondary,''),p_photo
  );
  v_player := (registration->>'player_id')::uuid;
  PERFORM public.swl_sign_player(p_team,v_player,false);
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(actor,v_player);
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES ('claimed',actor,actor,v_player,p_team);
  RETURN registration;
END $$;
REVOKE ALL ON FUNCTION public.swl_v58_claim_player_code(text),
  public.swl_v58_register_my_player(uuid,text,text,text,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_claim_player_code(text),
  public.swl_v58_register_my_player(uuid,text,text,text,text,text,text) TO authenticated;
COMMIT;
