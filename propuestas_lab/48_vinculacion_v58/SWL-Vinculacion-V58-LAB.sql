BEGIN;
ALTER TABLE swl_private.player_invitation
  ADD COLUMN issued_by uuid REFERENCES auth.users(id),
  ADD COLUMN issued_team uuid REFERENCES public.teams(id),
  ADD COLUMN verified_email text;
ALTER TABLE swl_private.player_invitation ADD CHECK (
  num_nonnulls(issued_by, issued_team, verified_email) IN (0, 3)
  AND issued_by IS DISTINCT FROM account_id
);
CREATE TABLE swl_private.player_link_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  action text NOT NULL CHECK (action IN ('issued', 'revoked', 'claimed')),
  actor uuid NOT NULL,
  account_id uuid NOT NULL,
  player_id uuid NOT NULL,
  team_id uuid,
  happened_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE swl_private.player_link_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.player_link_audit FROM PUBLIC, anon, authenticated;

CREATE FUNCTION swl_private.v58_check_link_issuer(
  p_actor uuid, p_team uuid, p_player uuid, p_target uuid DEFAULT NULL
) RETURNS void LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  PERFORM 1 FROM public.team_admins a
  WHERE a.team_id=p_team AND a.user_id=p_actor AND a.status='active' FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere administración activa del equipo.' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM public.rosters r
  WHERE r.team_id=p_team AND r.player_id=p_player AND NOT r.is_refuerzo AND r.removed_at IS NULL FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'La ficha debe pertenecer al roster principal.' USING ERRCODE='42501'; END IF;
  IF p_target=p_actor OR (
    (EXISTS (SELECT 1 FROM public.team_admins a WHERE a.team_id=p_team AND a.user_id=p_target AND a.status='active')
     OR EXISTS (SELECT 1 FROM public.team_managers m WHERE m.team_id=p_team AND m.user_id=p_target
       AND m.status='active' AND m.starts_at<=now() AND (m.expires_at IS NULL OR m.expires_at>now())))
    AND NOT EXISTS (SELECT 1 FROM public.teams t WHERE t.id=p_team AND t.created_by=p_actor)
  ) THEN
    RAISE EXCEPTION 'La cuenta de mánager requiere verificación independiente.' USING ERRCODE='42501';
  END IF;
END $$;
REVOKE ALL ON FUNCTION swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.swl_v58_player_invitation(
  p_team uuid, p_player uuid, p_action text DEFAULT 'status', p_email text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  target uuid;
  recipient_email text;
  token text;
  invite swl_private.player_invitation%ROWTYPE;
  matches bigint;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'Inicia sesión.' USING ERRCODE='42501'; END IF;
  IF p_action IS NULL OR p_action NOT IN ('status','issue','revoke') THEN
    RAISE EXCEPTION 'Acción inválida.' USING ERRCODE='22023';
  END IF;
  PERFORM pg_advisory_xact_lock(584801);
  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player);
  IF EXISTS (SELECT 1 FROM swl_private.player_identity i WHERE i.player_id=p_player) THEN
    IF p_action='status' THEN RETURN jsonb_build_object('state','linked'); END IF;
    RAISE EXCEPTION 'La ficha ya está vinculada.';
  END IF;
  SELECT * INTO invite FROM swl_private.player_invitation i WHERE i.player_id=p_player;
  IF p_action='status' THEN
    RETURN jsonb_build_object('state',CASE WHEN invite.expires_at>now() THEN 'pending' ELSE 'unlinked' END);
  END IF;
  IF invite.player_id IS NOT NULL AND invite.issued_team IS DISTINCT FROM p_team THEN
    RAISE EXCEPTION 'La invitación existente requiere revisión del emisor autorizado.' USING ERRCODE='42501';
  END IF;
  IF p_action='issue' THEN
    recipient_email := lower(btrim(p_email));
    SELECT count(*),min(u.id::text)::uuid INTO matches,target FROM auth.users u
    WHERE lower(u.email)=recipient_email AND u.email_confirmed_at IS NOT NULL;
    IF matches<>1 THEN RAISE EXCEPTION 'El destinatario debe tener una cuenta con correo verificado.'; END IF;
    PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player,target);
    IF EXISTS (SELECT 1 FROM swl_private.player_identity i WHERE i.account_id=target)
      OR EXISTS (SELECT 1 FROM swl_private.player_invitation i WHERE i.account_id=target AND i.player_id<>p_player) THEN
      RAISE EXCEPTION 'La cuenta ya tiene una ficha o invitación asociada.';
    END IF;
  END IF;
  IF invite.player_id IS NOT NULL THEN
    DELETE FROM swl_private.player_invitation WHERE player_id=p_player;
    INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
      VALUES ('revoked',actor,invite.account_id,p_player,p_team);
  END IF;
  IF p_action='revoke' THEN RETURN jsonb_build_object('state','unlinked'); END IF;
  token := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
  INSERT INTO swl_private.player_invitation(account_id,player_id,token_hash,expires_at,issued_by,issued_team,verified_email)
    VALUES(target,p_player,sha256(convert_to(token,'UTF8')),now()+interval '24 hours',actor,p_team,recipient_email);
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES ('issued',actor,target,p_player,p_team);
  RETURN jsonb_build_object('state','pending','token',token);
END $$;
REVOKE ALL ON FUNCTION public.swl_v58_player_invitation(uuid,uuid,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_player_invitation(uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.swl_v57_claim_player(p_token text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  account uuid := auth.uid();
  invite swl_private.player_invitation%ROWTYPE;
BEGIN
  IF account IS NULL OR coalesce(p_token,'') !~ '^[a-f0-9]{64}$' THEN
    RAISE EXCEPTION 'Invitación inválida o vencida.';
  END IF;
  PERFORM pg_advisory_xact_lock(584801);
  SELECT * INTO invite FROM swl_private.player_invitation i
  WHERE i.account_id=account AND i.expires_at>now()
    AND i.token_hash=sha256(convert_to(p_token,'UTF8')) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invitación inválida o vencida.'; END IF;
  IF invite.issued_by IS NOT NULL THEN
    PERFORM 1 FROM auth.users u WHERE u.id=account AND lower(u.email)=invite.verified_email
      AND u.email_confirmed_at IS NOT NULL FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'El correo verificado de la invitación cambió.'; END IF;
    PERFORM swl_private.v58_check_link_issuer(invite.issued_by,invite.issued_team,invite.player_id,account);
  END IF;
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(account,invite.player_id);
  DELETE FROM swl_private.player_invitation WHERE account_id=account;
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES ('claimed',account,account,invite.player_id,invite.issued_team);
END $$;
COMMIT;
