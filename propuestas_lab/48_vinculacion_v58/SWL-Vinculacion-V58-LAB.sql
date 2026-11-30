BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE auth.users,
  public.profiles,
  public.players,
  public.teams,
  public.rosters,
  public.team_admins,
  public.team_managers,
  public.team_admin_audit,
  public.team_admin_requests,
  public.swl_roster_history,
  public.swl_player_code_aliases,
  public.swl_live_games,
  public.swl_game_events,
  public.swl_game_lineups,
  public.swl_game_batting_turns,
  public.swl_v56_pitching_events,
  public.swl_v56_pitcher_changes,
  public.swl_v56_runner_identity,
  public.swl_v56_match_decisions,
  public.swl_v57_cancel_decisions,
  public.swl_push_outbox,
  swl_private.v57_dp_undo_state,
  swl_private.v57_knockout_audit,
  swl_private.v57_participation,
  swl_private.v57_participation_gate,
  swl_private.v57_cl_capture,
  swl_private.v57_cl_destinations,
  swl_private.player_identity,
  swl_private.player_invitation IN SHARE MODE;
CREATE TEMP VIEW swl_v58_link_integrity AS
SELECT 'auth.users' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM auth.users r) q
UNION ALL
SELECT 'public.profiles' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.profiles r) q
UNION ALL
SELECT 'public.players' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.players r) q
UNION ALL
SELECT 'public.teams' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.teams r) q
UNION ALL
SELECT 'public.rosters' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.rosters r) q
UNION ALL
SELECT 'public.team_admins' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_admins r) q
UNION ALL
SELECT 'public.team_managers' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_managers r) q
UNION ALL
SELECT 'public.team_admin_audit' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_admin_audit r) q
UNION ALL
SELECT 'public.team_admin_requests' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_admin_requests r) q
UNION ALL
SELECT 'public.swl_roster_history' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_roster_history r) q
UNION ALL
SELECT 'public.swl_player_code_aliases' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_player_code_aliases r) q
UNION ALL
SELECT 'public.swl_live_games' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_live_games r) q
UNION ALL
SELECT 'public.swl_game_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_game_events r) q
UNION ALL
SELECT 'public.swl_game_lineups' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_game_lineups r) q
UNION ALL
SELECT 'public.swl_game_batting_turns' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_game_batting_turns r) q
UNION ALL
SELECT 'public.swl_v56_pitching_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_pitching_events r) q
UNION ALL
SELECT 'public.swl_v56_pitcher_changes' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_pitcher_changes r) q
UNION ALL
SELECT 'public.swl_v56_runner_identity' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_runner_identity r) q
UNION ALL
SELECT 'public.swl_v56_match_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_match_decisions r) q
UNION ALL
SELECT 'public.swl_v57_cancel_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v57_cancel_decisions r) q
UNION ALL
SELECT 'public.swl_push_outbox' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_push_outbox r) q
UNION ALL
SELECT 'swl_private.v57_dp_undo_state' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_dp_undo_state r) q
UNION ALL
SELECT 'swl_private.v57_knockout_audit' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_knockout_audit r) q
UNION ALL
SELECT 'swl_private.v57_participation' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_participation r) q
UNION ALL
SELECT 'swl_private.v57_participation_gate' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_participation_gate r) q
UNION ALL
SELECT 'swl_private.v57_cl_capture' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_cl_capture r) q
UNION ALL
SELECT 'swl_private.v57_cl_destinations' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_cl_destinations r) q
UNION ALL
SELECT 'swl_private.player_identity' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.player_identity r) q
UNION ALL
SELECT 'swl_private.player_invitation' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5((to_jsonb(r) - ARRAY['issued_by','issued_team','verified_email'])::text) AS h FROM swl_private.player_invitation r) q;
CREATE TEMP TABLE swl_v58_link_before ON COMMIT DROP AS SELECT * FROM pg_temp.swl_v58_link_integrity;
DROP VIEW pg_temp.swl_v58_link_integrity;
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
SAVEPOINT swl_v58_link_fixtures;
DO $$
DECLARE
  issuer uuid := gen_random_uuid();
  recipient uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  main_team uuid := gen_random_uuid();
  other_team uuid := gen_random_uuid();
  player uuid := gen_random_uuid();
  founder_player uuid := gen_random_uuid();
  first_token text;
  token text;
BEGIN
  INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
    (issuer,'issuer@example.invalid',now()),
    (recipient,'recipient@example.invalid',now()),
    (outsider,'outsider@example.invalid',NULL);
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (main_team,'Equipo de prueba','Santo Domingo','SWL-99881',issuer),
    (other_team,'Equipo de refuerzo','Santo Domingo','SWL-99882',outsider);
  INSERT INTO public.team_admins(team_id,user_id) VALUES
    (main_team,issuer),(main_team,recipient),(other_team,outsider);
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(player,'SWL-99881','Identidad','Existente');
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo)
    VALUES(main_team,player,false),(other_team,player,true);
  IF has_function_privilege('anon','public.swl_v58_player_invitation(uuid,uuid,text,text)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.player_link_audit','SELECT') THEN
    RAISE EXCEPTION 'Permisos incorrectos';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
  BEGIN
    PERFORM public.swl_v58_player_invitation(other_team,player,'issue','recipient@example.invalid');
    RAISE EXCEPTION 'Emisión indebida como refuerzo';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',recipient::text,true);
  BEGIN
    PERFORM public.swl_v58_player_invitation(main_team,player,'issue','recipient@example.invalid');
    RAISE EXCEPTION 'Autoemisión indebida';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',issuer::text,true);
  BEGIN
    PERFORM public.swl_v58_player_invitation(main_team,player,'issue','outsider@example.invalid');
    RAISE EXCEPTION 'Se aceptó un correo sin confirmar';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El destinatario debe tener una cuenta con correo verificado.' THEN RAISE; END IF;
  END;
  first_token := public.swl_v58_player_invitation(main_team,player,'issue','RECIPIENT@example.invalid')->>'token';
  IF public.swl_v58_player_invitation(main_team,player)->>'state' <> 'pending' OR length(first_token) <> 64 THEN
    RAISE EXCEPTION 'Emisión incorrecta';
  END IF;
  PERFORM public.swl_v58_player_invitation(main_team,player,'revoke');
  IF public.swl_v58_player_invitation(main_team,player)->>'state' <> 'unlinked' THEN
    RAISE EXCEPTION 'Revocación incorrecta';
  END IF;
  token := public.swl_v58_player_invitation(main_team,player,'issue','recipient@example.invalid')->>'token';
  PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
  BEGIN
    PERFORM public.swl_v57_claim_player(token);
    RAISE EXCEPTION 'Canje indebido por tercero';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invitación inválida o vencida.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',recipient::text,true);
  BEGIN
    PERFORM public.swl_v57_claim_player(first_token);
    RAISE EXCEPTION 'Canje de un token revocado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invitación inválida o vencida.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='changed@example.invalid' WHERE id=recipient;
  BEGIN
    PERFORM public.swl_v57_claim_player(token);
    RAISE EXCEPTION 'Canje con correo cambiado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El correo verificado de la invitación cambió.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='recipient@example.invalid' WHERE id=recipient;
  PERFORM public.swl_v57_claim_player(token);
  BEGIN
    PERFORM public.swl_v57_claim_player(token);
    RAISE EXCEPTION 'Canje duplicado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invitación inválida o vencida.' THEN RAISE; END IF;
  END;
  IF (SELECT count(*) FROM swl_private.player_link_audit WHERE player_id=player)<>4
    OR NOT EXISTS (SELECT 1 FROM swl_private.player_identity WHERE player_id=player AND account_id=recipient)
    OR (SELECT count(*) FROM public.players WHERE universal_id='SWL-99881')<>1 THEN
    RAISE EXCEPTION 'Auditoría o identidad incorrecta';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',issuer::text,true);
  IF public.swl_v58_player_invitation(main_team,player)->>'state' <> 'linked' THEN
    RAISE EXCEPTION 'Estado vinculado incorrecto';
  END IF;
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(founder_player,'SWL-99882','Fundador','Verificado');
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo) VALUES (main_team,founder_player,false);
  token := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
  -- Simula al operador privilegiado después de la verificación independiente.
  INSERT INTO swl_private.player_invitation(account_id,player_id,token_hash,expires_at)
  VALUES(issuer,founder_player,sha256(convert_to(token,'UTF8')),now()+interval '15 minutes');
  PERFORM public.swl_v57_claim_player(token);
  IF NOT EXISTS (SELECT FROM swl_private.player_identity WHERE account_id=issuer AND player_id=founder_player)
    OR NOT EXISTS (SELECT FROM swl_private.player_link_audit WHERE account_id=issuer AND player_id=founder_player AND action='claimed')
    OR NOT EXISTS (SELECT FROM public.team_admins WHERE user_id=issuer AND team_id=main_team AND status='active')
    OR EXISTS (SELECT FROM swl_private.player_invitation WHERE account_id=issuer) THEN
    RAISE EXCEPTION 'Falló el canje excepcional del fundador';
  END IF;
END $$;
ROLLBACK TO SAVEPOINT swl_v58_link_fixtures;
RELEASE SAVEPOINT swl_v58_link_fixtures;
CREATE TEMP VIEW swl_v58_link_integrity AS
SELECT 'auth.users' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM auth.users r) q
UNION ALL
SELECT 'public.profiles' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.profiles r) q
UNION ALL
SELECT 'public.players' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.players r) q
UNION ALL
SELECT 'public.teams' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.teams r) q
UNION ALL
SELECT 'public.rosters' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.rosters r) q
UNION ALL
SELECT 'public.team_admins' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_admins r) q
UNION ALL
SELECT 'public.team_managers' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_managers r) q
UNION ALL
SELECT 'public.team_admin_audit' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_admin_audit r) q
UNION ALL
SELECT 'public.team_admin_requests' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.team_admin_requests r) q
UNION ALL
SELECT 'public.swl_roster_history' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_roster_history r) q
UNION ALL
SELECT 'public.swl_player_code_aliases' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_player_code_aliases r) q
UNION ALL
SELECT 'public.swl_live_games' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_live_games r) q
UNION ALL
SELECT 'public.swl_game_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_game_events r) q
UNION ALL
SELECT 'public.swl_game_lineups' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_game_lineups r) q
UNION ALL
SELECT 'public.swl_game_batting_turns' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_game_batting_turns r) q
UNION ALL
SELECT 'public.swl_v56_pitching_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_pitching_events r) q
UNION ALL
SELECT 'public.swl_v56_pitcher_changes' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_pitcher_changes r) q
UNION ALL
SELECT 'public.swl_v56_runner_identity' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_runner_identity r) q
UNION ALL
SELECT 'public.swl_v56_match_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v56_match_decisions r) q
UNION ALL
SELECT 'public.swl_v57_cancel_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_v57_cancel_decisions r) q
UNION ALL
SELECT 'public.swl_push_outbox' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM public.swl_push_outbox r) q
UNION ALL
SELECT 'swl_private.v57_dp_undo_state' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_dp_undo_state r) q
UNION ALL
SELECT 'swl_private.v57_knockout_audit' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_knockout_audit r) q
UNION ALL
SELECT 'swl_private.v57_participation' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_participation r) q
UNION ALL
SELECT 'swl_private.v57_participation_gate' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_participation_gate r) q
UNION ALL
SELECT 'swl_private.v57_cl_capture' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_cl_capture r) q
UNION ALL
SELECT 'swl_private.v57_cl_destinations' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.v57_cl_destinations r) q
UNION ALL
SELECT 'swl_private.player_identity' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5(to_jsonb(r)::text) AS h FROM swl_private.player_identity r) q
UNION ALL
SELECT 'swl_private.player_invitation' AS relation, count(*) AS rows, md5(coalesce(string_agg(h, '' ORDER BY h), '')) AS fingerprint FROM (SELECT md5((to_jsonb(r) - ARRAY['issued_by','issued_team','verified_email'])::text) AS h FROM swl_private.player_invitation r) q;
DO $integrity$
BEGIN
  IF has_function_privilege('anon','public.swl_v58_player_invitation(uuid,uuid,text,text)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v58_player_invitation(uuid,uuid,text,text)','EXECUTE')
    OR has_function_privilege('anon','public.swl_v57_claim_player(text)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v57_claim_player(text)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.player_invitation','INSERT')
    OR has_table_privilege('authenticated','swl_private.player_link_audit','SELECT')
    OR (SELECT count(*) FROM pg_class WHERE oid IN (
         'swl_private.player_link_audit'::regclass, 'swl_private.player_invitation'::regclass,
         'swl_private.player_identity'::regclass) AND relrowsecurity) <> 3 THEN
    RAISE EXCEPTION 'SWL_V58_LINK_PERMISSIONS_MISMATCH';
  END IF;
  IF EXISTS (SELECT * FROM pg_temp.swl_v58_link_integrity EXCEPT SELECT * FROM pg_temp.swl_v58_link_before)
    OR EXISTS (SELECT * FROM pg_temp.swl_v58_link_before EXCEPT SELECT * FROM pg_temp.swl_v58_link_integrity)
    OR EXISTS (SELECT FROM swl_private.player_link_audit)
    OR EXISTS (SELECT FROM swl_private.player_invitation WHERE num_nonnulls(issued_by,issued_team,verified_email)>0) THEN
    RAISE EXCEPTION 'SWL_V58_LINK_INTEGRITY_MISMATCH';
  END IF;
END $integrity$;
DROP VIEW pg_temp.swl_v58_link_integrity;
COMMIT;
