BEGIN;
SET LOCAL lock_timeout = '5s';
DO $dependencies$
BEGIN
  IF to_regprocedure('public.swl_v58_player_invitation(uuid,uuid,text,text)') IS NULL
    OR to_regprocedure('public.swl_v56_record_plate_action(uuid,bigint,text,uuid)') IS NULL
    OR to_regprocedure('public.swl_accept_admin(uuid)') IS NULL
    OR to_regclass('swl_private.player_link_audit') IS NULL THEN
    RAISE EXCEPTION 'Instala la base de vinculación V5.8 y las RPC deportivas primero.';
  END IF;
END $dependencies$;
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
CREATE TEMP VIEW swl_v58_roles_integrity AS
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
CREATE TEMP TABLE swl_v58_roles_before ON COMMIT DROP AS
  SELECT * FROM pg_temp.swl_v58_roles_integrity;
CREATE TEMP TABLE swl_v58_sequences_before (
  seq regclass PRIMARY KEY, last_value bigint NOT NULL, is_called boolean NOT NULL
) ON COMMIT DROP;
-- Las secuencias internas de Auth pueden avanzar por actividad ajena a las pruebas.
DO $sequences$
DECLARE s record; last_used bigint; called boolean;
BEGIN
  FOR s IN SELECT p.seqrelid::regclass AS seq FROM pg_sequence p JOIN pg_class c ON c.oid=p.seqrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','swl_private')
    ORDER BY p.seqrelid
  LOOP
    EXECUTE format('SELECT last_value,is_called FROM %s',s.seq) INTO last_used,called;
    INSERT INTO pg_temp.swl_v58_sequences_before VALUES(s.seq,last_used,called);
  END LOOP;
END $sequences$;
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
CREATE TABLE swl_private.team_owner (
  team_id uuid PRIMARY KEY REFERENCES public.teams(id),
  admin_id uuid NOT NULL REFERENCES public.team_admins(id)
);
ALTER TABLE swl_private.team_owner ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.team_owner FROM PUBLIC,anon,authenticated;

CREATE FUNCTION swl_private.v58_owner(p_team uuid) RETURNS uuid
LANGUAGE sql STABLE SET search_path='' AS $$
  SELECT a.user_id FROM public.team_admins a JOIN public.teams t ON t.id=a.team_id
    LEFT JOIN swl_private.team_owner o ON o.team_id=t.id
  WHERE a.team_id=p_team AND a.status='active'
  ORDER BY (a.id IS NOT DISTINCT FROM o.admin_id) DESC,
           (a.user_id IS NOT DISTINCT FROM t.created_by) DESC,a.created_at,a.id LIMIT 1
$$;

CREATE OR REPLACE FUNCTION swl_private.v58_check_link_issuer(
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
    AND p_actor IS DISTINCT FROM swl_private.v58_owner(p_team)
  ) THEN
    RAISE EXCEPTION 'La cuenta de mánager requiere verificación independiente.' USING ERRCODE='42501';
  END IF;
END $$;
REVOKE ALL ON FUNCTION swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION swl_private.v58_capacity(p_team uuid) RETURNS integer
LANGUAGE sql VOLATILE SET search_path='' AS $$
  SELECT count(*)::integer FROM (
    SELECT a.user_id FROM public.team_admins a WHERE a.team_id=p_team AND a.status='active'
    UNION
    SELECT m.user_id FROM public.team_managers m WHERE m.team_id=p_team AND m.status='active'
      AND (m.expires_at IS NULL OR m.expires_at>now())
  ) occupants
$$;

CREATE OR REPLACE FUNCTION public.swl_check_admin_capacity() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF NEW.status <> 'active' THEN RETURN NEW; END IF;
  PERFORM 1 FROM public.teams WHERE id=NEW.team_id FOR UPDATE;
  IF swl_private.v58_capacity(NEW.team_id)>=2
    AND NOT EXISTS (SELECT FROM public.team_admins a WHERE a.team_id=NEW.team_id AND a.user_id=NEW.user_id AND a.status='active')
    AND NOT EXISTS (SELECT FROM public.team_managers m WHERE m.team_id=NEW.team_id AND m.user_id=NEW.user_id AND m.status='active'
      AND (m.expires_at IS NULL OR m.expires_at>now())) THEN
    RAISE EXCEPTION 'El equipo ya tiene dos mánagers activos.';
  END IF;
  RETURN NEW;
END $$;
-- Las inserciones o reactivaciones directas de nombramientos también respetan el cupo.
CREATE TRIGGER swl_v58_manager_capacity BEFORE INSERT OR UPDATE OF status,team_id,user_id,expires_at
ON public.team_managers FOR EACH ROW EXECUTE FUNCTION public.swl_check_admin_capacity();

CREATE FUNCTION public.swl_v58_team_roles(p_team uuid DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid := auth.uid();
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'Inicia sesión.' USING ERRCODE='42501'; END IF;
  RETURN jsonb_build_object(
    'owner',CASE WHEN p_team IS NOT NULL AND public.swl_can_manage_roster(p_team)
      THEN swl_private.v58_owner(p_team)=actor ELSE false END,
    'requests',coalesce((SELECT jsonb_agg(jsonb_build_object('id',r.id,'name',t.name,'kind',r.request_type,
          'incoming',r.target_user_id=actor) ORDER BY r.created_at)
      FROM public.team_admin_requests r JOIN public.teams t ON t.id=r.team_id
      WHERE r.status='pending' AND r.expires_at>now()
        AND (r.requested_by=actor OR r.target_user_id=actor)),'[]'::jsonb),
    'members',coalesce((SELECT jsonb_agg(jsonb_build_object('id',m.user_id,'name',coalesce(nullif(pr.full_name,''),'Mánager'),
          'self',m.user_id=actor,'owner',m.user_id=swl_private.v58_owner(p_team),'expires',m.expires))
      FROM (
        SELECT a.user_id,NULL::timestamptz expires FROM public.team_admins a WHERE a.team_id=p_team AND a.status='active'
        UNION ALL
        SELECT x.user_id,max(x.expires_at) FROM public.team_managers x WHERE x.team_id=p_team AND x.status='active'
          AND x.starts_at<=now() AND (x.expires_at IS NULL OR x.expires_at>now())
          AND NOT EXISTS (SELECT FROM public.team_admins a WHERE a.team_id=p_team AND a.user_id=x.user_id AND a.status='active')
        GROUP BY x.user_id
      ) m LEFT JOIN public.profiles pr ON pr.id=m.user_id
      WHERE public.swl_can_manage_roster(p_team)),'[]'::jsonb)
  );
END $$;

-- Cambia solo la asignación administrativa. La versión deportiva queda intacta.
CREATE FUNCTION swl_private.v58_handoff_games(p_team uuid,p_outgoing uuid,p_successor uuid) RETURNS integer
LANGUAGE plpgsql SET search_path='' AS $$
DECLARE affected integer;
BEGIN
  IF p_successor IS NULL OR p_successor=p_outgoing THEN
    RAISE EXCEPTION 'Se requiere un sucesor autorizado.';
  END IF;
  IF EXISTS (SELECT FROM public.swl_live_games g WHERE g.status IN ('SCHEDULED','IN_PROGRESS','FINAL')
    AND ((g.home_team_id=p_team AND g.home_manager_id=p_outgoing AND g.away_manager_id=p_successor)
      OR (g.away_team_id=p_team AND g.away_manager_id=p_outgoing AND g.home_manager_id=p_successor))) THEN
    RAISE EXCEPTION 'El sucesor ya representa al rival en un encuentro abierto.';
  END IF;
  UPDATE public.swl_live_games g SET
    home_manager_id=CASE WHEN g.home_team_id=p_team THEN p_successor ELSE g.home_manager_id END,
    away_manager_id=CASE WHEN g.away_team_id=p_team THEN p_successor ELSE g.away_manager_id END,
    updated_at=clock_timestamp()
  WHERE g.status IN ('SCHEDULED','IN_PROGRESS','FINAL')
    AND ((g.home_team_id=p_team AND g.home_manager_id=p_outgoing)
      OR (g.away_team_id=p_team AND g.away_manager_id=p_outgoing));
  GET DIAGNOSTICS affected=ROW_COUNT;
  RETURN affected;
END $$;
REVOKE ALL ON FUNCTION swl_private.v58_handoff_games(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.swl_v58_change_team_role(p_action text, p_team uuid DEFAULT NULL,
  p_email text DEFAULT NULL,p_target uuid DEFAULT NULL,p_request uuid DEFAULT NULL,p_hours integer DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid := auth.uid(); target uuid := p_target; owner_id uuid;
  request public.team_admin_requests%ROWTYPE; target_admin uuid; outgoing_admin uuid; request_id uuid;
BEGIN
  IF actor IS NULL OR p_action IS NULL THEN RAISE EXCEPTION 'Inicia sesión.' USING ERRCODE='42501'; END IF;
  IF p_action IN ('accept','reject','cancel') THEN
    SELECT team_id INTO p_team FROM public.team_admin_requests WHERE id=p_request;
  END IF;
  PERFORM 1 FROM public.teams WHERE id=p_team FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Equipo o solicitud inexistente.'; END IF;
  owner_id := swl_private.v58_owner(p_team);
  IF p_action='reject' THEN PERFORM public.swl_reject_admin_request(p_request); RETURN; END IF;
  IF p_action='cancel' THEN PERFORM public.swl_cancel_admin_request(p_request); RETURN; END IF;
  IF p_action='accept' THEN
    SELECT * INTO request FROM public.team_admin_requests WHERE id=p_request FOR UPDATE;
    IF request.target_user_id IS DISTINCT FROM actor OR request.status<>'pending' OR request.expires_at<=now()
      OR request.requested_by IS DISTINCT FROM owner_id THEN
      RAISE EXCEPTION 'Solicitud no disponible.' USING ERRCODE='42501';
    END IF;
    IF request.request_type='invite' THEN PERFORM public.swl_accept_admin(p_request); RETURN; END IF;
    PERFORM 1 FROM auth.users u WHERE u.id=actor AND u.email_confirmed_at IS NOT NULL FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Confirma tu correo.'; END IF;
    PERFORM swl_private.v58_handoff_games(p_team,owner_id,actor);
    UPDATE public.team_admins SET status='revoked',revoked_at=now()
      WHERE id=request.replace_admin_id AND team_id=p_team AND user_id=owner_id AND status='active';
    IF NOT FOUND THEN RAISE EXCEPTION 'El titular cambió.'; END IF;
    UPDATE public.team_managers SET status='revoked' WHERE team_id=p_team AND user_id IN (actor,owner_id) AND status='active';
    SELECT id INTO target_admin FROM public.team_admins WHERE team_id=p_team AND user_id=actor AND status='active';
    IF NOT FOUND THEN
      INSERT INTO public.team_admins(team_id,user_id,appointed_by) VALUES(p_team,actor,owner_id) RETURNING id INTO target_admin;
    END IF;
    INSERT INTO swl_private.team_owner VALUES(p_team,target_admin)
      ON CONFLICT(team_id) DO UPDATE SET admin_id=excluded.admin_id;
    UPDATE public.team_admin_requests SET status='accepted',resolved_at=now() WHERE id=p_request;
    UPDATE public.team_admin_requests SET status='cancelled',resolved_at=now()
      WHERE team_id=p_team AND status='pending' AND requested_by=owner_id;
    INSERT INTO public.team_admin_audit(team_id,actor_id,target_user_id,action)
      VALUES(p_team,actor,owner_id,'ADMIN_TRANSFER_ACCEPTED');
    RETURN;
  END IF;
  IF p_action='resign' THEN
    IF actor=owner_id OR NOT public.swl_can_manage_roster(p_team) THEN
      RAISE EXCEPTION 'El titular debe transferir el equipo antes de salir.' USING ERRCODE='42501';
    END IF;
    target := actor;
  ELSIF actor IS DISTINCT FROM owner_id THEN
    RAISE EXCEPTION 'La operación corresponde al titular.' USING ERRCODE='42501';
  END IF;
  IF p_action='recover_games' THEN
    FOR target IN
      SELECT DISTINCT m.user_id FROM public.team_managers m WHERE m.team_id=p_team
        AND m.manager_type='temporary' AND (m.status='revoked' OR m.expires_at<=now())
        AND NOT EXISTS (SELECT FROM public.team_admins a WHERE a.team_id=p_team AND a.user_id=m.user_id AND a.status='active')
        AND NOT EXISTS (SELECT FROM public.team_managers x WHERE x.team_id=p_team AND x.user_id=m.user_id
          AND x.status='active' AND x.starts_at<=now() AND (x.expires_at IS NULL OR x.expires_at>now()))
    LOOP
      IF swl_private.v58_handoff_games(p_team,target,actor)>0 THEN
        INSERT INTO public.team_admin_audit(team_id,actor_id,target_user_id,action)
          VALUES(p_team,actor,target,'GAME_MANAGER_RECOVERED');
      END IF;
    END LOOP;
    RETURN;
  END IF;
  IF p_action IN ('invite','temporary','transfer') THEN
    SELECT u.id INTO STRICT target FROM auth.users u WHERE lower(u.email)=lower(btrim(p_email))
      AND u.email_confirmed_at IS NOT NULL;
    IF target=actor THEN RAISE EXCEPTION 'Selecciona otra cuenta.'; END IF;
  END IF;
  IF p_action='invite' THEN PERFORM public.swl_invite_admin(p_team,target); RETURN; END IF;
  IF p_action='transfer' THEN
    IF EXISTS (SELECT FROM public.team_admin_requests r WHERE r.team_id=p_team AND r.request_type='transfer'
        AND r.status='pending' AND r.expires_at>now()) THEN
      RAISE EXCEPTION 'Ya hay una transferencia pendiente.';
    END IF;
    SELECT id INTO STRICT outgoing_admin FROM public.team_admins WHERE team_id=p_team AND user_id=actor AND status='active';
    INSERT INTO public.team_admin_requests(team_id,requested_by,target_user_id,request_type,replace_admin_id)
      VALUES(p_team,actor,target,'transfer',outgoing_admin) RETURNING id INTO request_id;
    INSERT INTO public.team_admin_audit(team_id,actor_id,target_user_id,action,details)
      VALUES(p_team,actor,target,'ADMIN_TRANSFER_REQUESTED',jsonb_build_object('request_id',request_id));
    RETURN;
  END IF;
  IF p_action='temporary' THEN
    IF p_hours IS NULL OR p_hours NOT BETWEEN 1 AND 720 THEN RAISE EXCEPTION 'Duración inválida.'; END IF;
    IF EXISTS (SELECT FROM public.team_admins WHERE team_id=p_team AND user_id=target AND status='active')
      OR EXISTS (SELECT FROM public.team_managers WHERE team_id=p_team AND user_id=target AND status='active'
        AND (expires_at IS NULL OR expires_at>now())) THEN RAISE EXCEPTION 'La cuenta ya administra el equipo.'; END IF;
    INSERT INTO public.team_managers(team_id,user_id,manager_type,expires_at,appointed_by)
      VALUES(p_team,target,'temporary',now()+make_interval(hours=>p_hours),actor);
    INSERT INTO public.team_admin_audit(team_id,actor_id,target_user_id,action,details)
      VALUES(p_team,actor,target,'TEMPORARY_MANAGER_APPOINTED',jsonb_build_object('hours',p_hours));
    RETURN;
  END IF;
  IF p_action NOT IN ('resign','revoke') OR target IS NULL OR target=owner_id THEN
    RAISE EXCEPTION 'Operación administrativa inválida.';
  END IF;
  IF NOT EXISTS (SELECT FROM public.team_admins WHERE team_id=p_team AND user_id=target AND status='active')
    AND NOT EXISTS (SELECT FROM public.team_managers WHERE team_id=p_team AND user_id=target AND status='active') THEN
    RAISE EXCEPTION 'No hay un nombramiento que retirar.';
  END IF;
  PERFORM swl_private.v58_handoff_games(p_team,target,owner_id);
  UPDATE public.team_admins SET status='revoked',revoked_at=now()
    WHERE team_id=p_team AND user_id=target AND status='active';
  UPDATE public.team_managers SET status='revoked'
    WHERE team_id=p_team AND user_id=target AND status='active';
  UPDATE public.team_admin_requests SET status='cancelled',resolved_at=now()
    WHERE team_id=p_team AND requested_by=target AND status='pending';
  INSERT INTO public.team_admin_audit(team_id,actor_id,target_user_id,action)
    VALUES(p_team,actor,target,CASE WHEN p_action='resign' THEN 'MANAGER_RESIGNED' ELSE 'ADMIN_REVOKED' END);
EXCEPTION WHEN no_data_found OR too_many_rows THEN
  RAISE EXCEPTION 'La operación requiere una cuenta única con correo confirmado.';
END $$;

-- Impide que una asignación almacenada en un partido conserve permisos de escritura
-- después del cese. Se respetan asignaciones externas sin nombramiento de equipo.
CREATE FUNCTION swl_private.v58_guard_game_manager() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid := auth.uid(); represented uuid;
BEGIN
  IF actor IS NULL THEN RETURN NEW; END IF;
  represented := CASE WHEN actor=OLD.home_manager_id THEN OLD.home_team_id
                      WHEN actor=OLD.away_manager_id THEN OLD.away_team_id END;
  IF represented IS NOT NULL AND NOT public.swl_can_manage_roster(represented)
    AND (EXISTS (SELECT FROM public.team_admins WHERE team_id=represented AND user_id=actor)
      OR EXISTS (SELECT FROM public.team_managers WHERE team_id=represented AND user_id=actor)) THEN
    RAISE EXCEPTION 'El permiso administrativo para este equipo terminó.' USING ERRCODE='42501';
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION swl_private.v58_guard_game_manager() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER swl_v58_guard_game_manager BEFORE UPDATE ON public.swl_live_games
FOR EACH ROW EXECUTE FUNCTION swl_private.v58_guard_game_manager();

REVOKE ALL ON FUNCTION public.swl_v58_team_roles(uuid),public.swl_v58_change_team_role(text,uuid,text,uuid,uuid,integer)
  FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_team_roles(uuid),public.swl_v58_change_team_role(text,uuid,text,uuid,uuid,integer)
  TO authenticated;
REVOKE EXECUTE ON FUNCTION public.swl_invite_admin(uuid,uuid),public.swl_revoke_admin(uuid,uuid),
  public.swl_request_admin_transfer(uuid,uuid),public.swl_accept_admin_transfer(uuid),
  public.swl_accept_admin(uuid) FROM PUBLIC,anon,authenticated;

SAVEPOINT swl_v58_role_fixtures;
-- Solo las RPC de registro, auditoría de roles y anotación consumen estas secuencias.
-- Las demás inserciones de prueba usan UUID o códigos explícitos cuando corresponde.
-- RESTART dentro del SAVEPOINT permite revertir los nextval de esas RPC.
DO $sandbox_sequences$
DECLARE s record;
BEGIN
  FOR s IN SELECT b.*,p.seqincrement FROM pg_temp.swl_v58_sequences_before b
    JOIN pg_sequence p ON p.seqrelid=b.seq
    WHERE b.seq IN ('public.swl_player_code_seq'::regclass,
                    'public.team_admin_audit_id_seq'::regclass,
                    'public.swl_game_events_id_seq'::regclass)
    ORDER BY b.seq
  LOOP
    EXECUTE format('ALTER SEQUENCE %s RESTART WITH %s',s.seq,
      s.last_value + CASE WHEN s.is_called THEN s.seqincrement ELSE 0 END);
  END LOOP;
END $sandbox_sequences$;
DO $$
DECLARE
  issuer uuid := gen_random_uuid();
  recipient uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  main_team uuid := gen_random_uuid();
  other_team uuid := gen_random_uuid();
  player uuid := gen_random_uuid();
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
    PERFORM public.swl_v58_claim_player_code('SWL-99881');
    RAISE EXCEPTION 'Canje indebido por tercero';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',recipient::text,true);
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99883');
    RAISE EXCEPTION 'Canje con código distinto al autorizado';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='changed@example.invalid' WHERE id=recipient;
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99881');
    RAISE EXCEPTION 'Canje con correo cambiado';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
  END;
  UPDATE auth.users SET email='recipient@example.invalid' WHERE id=recipient;
  PERFORM public.swl_v58_claim_player_code('SWL-99881');
  BEGIN
    PERFORM public.swl_v58_claim_player_code('SWL-99881');
    RAISE EXCEPTION 'Canje duplicado';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'No hay autorización vigente para ese código.' THEN RAISE; END IF;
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
  IF public.swl_v58_register_my_player(main_team,'Mi','Ficha','11','P',NULL,NULL)->>'universal_id'
    !~ '^SWL-[0-9]{4,}$' THEN RAISE EXCEPTION 'Registro propio inválido'; END IF;
  BEGIN
    PERFORM public.swl_v58_register_my_player(main_team,'Mi','Ficha','11','P',NULL,NULL);
    RAISE EXCEPTION 'Registro propio duplicado';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Tu cuenta ya tiene una ficha vinculada o una autorización pendiente.' THEN RAISE; END IF;
  END;
END $$;
DO $$
DECLARE owner_id uuid := gen_random_uuid(); successor uuid := gen_random_uuid();
  temp_id uuid := gen_random_uuid(); team uuid := gen_random_uuid(); other uuid := gen_random_uuid();
  request_id uuid; v_game uuid; player uuid := gen_random_uuid();
BEGIN
  INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
    (owner_id,'roles-owner@example.invalid',now()),(successor,'roles-next@example.invalid',now()),
    (temp_id,'roles-temp@example.invalid',now());
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (team,'Roles de prueba','Santo Domingo','SWL-99851',owner_id),
    (other,'Otro equipo','Santo Domingo','SWL-99852',owner_id);
  INSERT INTO public.team_admins(team_id,user_id) VALUES (team,owner_id),(other,owner_id);
  INSERT INTO public.players(id,universal_id,first_name,last_name) VALUES(player,'SWL-99851','Jugador','Prueba');
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(owner_id,player);
  INSERT INTO public.swl_live_games(game_pin,status,home_team_id,away_team_id,home_manager_id,away_manager_id,created_by,is_top)
    VALUES('SWL-998551','IN_PROGRESS',team,other,owner_id,temp_id,owner_id,false) RETURNING id INTO v_game;
  INSERT INTO swl_private.v57_participation_gate(id) VALUES(true) ON CONFLICT DO NOTHING;
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo) VALUES(team,player,false);
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    SELECT gen_random_uuid(),'SWL-99861'||n,'Bateador','Temporal' FROM generate_series(1,8) n;
  INSERT INTO public.rosters(team_id,player_id,is_refuerzo)
    SELECT team,p.id,false FROM public.players p WHERE p.universal_id ~ '^SWL-99861[1-8]$';
  INSERT INTO public.swl_game_lineups(game_id,team_id,lineup,submitted_by)
    SELECT v_game,team,jsonb_build_array(jsonb_build_object('player_id',player)) ||
      jsonb_agg(jsonb_build_object('player_id',p.id) ORDER BY p.universal_id),owner_id
    FROM public.players p WHERE p.universal_id ~ '^SWL-99861[1-8]$';
  INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order) VALUES(v_game,team,1);
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  PERFORM public.swl_v58_change_team_role('temporary',team,'roles-temp@example.invalid',p_hours=>24);
  IF swl_private.v58_capacity(team)<>2 THEN RAISE EXCEPTION 'Cupo temporal no registrado'; END IF;
  BEGIN
    INSERT INTO public.team_admins(team_id,user_id) VALUES(team,successor);
    RAISE EXCEPTION 'Tercer mánager admitido';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El equipo ya tiene dos mánagers activos.' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub',temp_id::text,true);
  IF NOT public.swl_can_manage_roster(team) OR NOT (public.swl_v58_team_roles(team)->'members' @> jsonb_build_array(jsonb_build_object('id',temp_id))) THEN
    RAISE EXCEPTION 'Acceso temporal ausente';
  END IF;
  BEGIN
    PERFORM public.swl_v58_change_team_role('transfer',team,'roles-temp@example.invalid');
    RAISE EXCEPTION 'Autopromoción indebida';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.swl_v58_change_team_role('resign',team);
  IF public.swl_can_manage_roster(team) THEN RAISE EXCEPTION 'La renuncia conservó permisos'; END IF;
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  BEGIN
    PERFORM public.swl_v58_change_team_role('resign',team);
    RAISE EXCEPTION 'Salida indebida del titular';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.swl_v58_change_team_role('invite',team,'roles-next@example.invalid');
  SELECT id INTO STRICT request_id FROM public.team_admin_requests WHERE team_id=team AND request_type='invite';
  PERFORM set_config('request.jwt.claim.sub',successor::text,true);
  PERFORM public.swl_v58_change_team_role('accept',p_request=>request_id);
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  PERFORM public.swl_v58_change_team_role('transfer',team,'roles-next@example.invalid');
  SELECT id INTO STRICT request_id FROM public.team_admin_requests WHERE team_id=team AND request_type='transfer';
  IF swl_private.v58_owner(team)<>owner_id THEN RAISE EXCEPTION 'Transferencia unilateral'; END IF;
  PERFORM set_config('request.jwt.claim.sub',temp_id::text,true);
  BEGIN
    PERFORM public.swl_v58_change_team_role('accept',p_request=>request_id);
    RAISE EXCEPTION 'Aceptación de tercero';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',successor::text,true);
  PERFORM public.swl_v58_change_team_role('accept',p_request=>request_id);
  IF swl_private.v58_owner(team)<>successor THEN RAISE EXCEPTION 'Titular incorrecto'; END IF;
  PERFORM public.swl_v58_register_my_player(team,'Sucesor','Pelotero','17','P',NULL,NULL);
  IF public.swl_v57_my_player() IS NULL OR NOT public.swl_can_manage_roster(team)
    OR public.swl_v57_spectator_box_source(v_game) IS NULL
    OR (SELECT count(*) FROM swl_private.player_identity WHERE account_id=successor)<>1 THEN
    RAISE EXCEPTION 'Una cuenta no pudo conservar acceso a las tres experiencias';
  END IF;
  PERFORM public.swl_v58_change_team_role('temporary',team,'roles-temp@example.invalid',p_hours=>24);
  PERFORM public.swl_v58_change_team_role('revoke',team,p_target=>temp_id);
  INSERT INTO public.team_managers(team_id,user_id,manager_type,starts_at,expires_at)
    VALUES(team,temp_id,'temporary',now()-interval '2 hours',now()-interval '1 hour');
  PERFORM set_config('request.jwt.claim.sub',temp_id::text,true);
  IF public.swl_can_manage_roster(team) OR swl_private.v58_capacity(team)<>1 THEN RAISE EXCEPTION 'Caducidad incorrecta'; END IF;
  PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
  IF public.swl_can_manage_roster(team) OR NOT public.swl_can_manage_roster(other)
    OR NOT EXISTS (SELECT FROM swl_private.player_identity WHERE account_id=owner_id AND player_id=player)
    OR NOT EXISTS (SELECT FROM public.team_admin_audit WHERE team_id=team AND action='ADMIN_TRANSFER_ACCEPTED') THEN
    RAISE EXCEPTION 'Identidad, auditoría u otros equipos no preservados';
  END IF;
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=v_game AND home_manager_id=successor
    AND away_manager_id=temp_id AND version=0 AND balls=0 AND status='IN_PROGRESS') THEN
    RAISE EXCEPTION 'El relevo cambió el estado deportivo';
  END IF;
  BEGIN
    PERFORM public.swl_v56_record_plate_action(v_game,0,'BALL',player);
    RAISE EXCEPTION 'El saliente conservó permiso de anotación';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub',successor::text,true);
  PERFORM public.swl_v56_record_plate_action(v_game,0,'BALL',player);
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=v_game AND balls=1 AND version=1) THEN
    RAISE EXCEPTION 'El sucesor no pudo continuar la anotación';
  END IF;
  -- Una asignación temporal expirada se puede recuperar sin tocar el tanteo.
  UPDATE public.swl_live_games SET home_manager_id=temp_id,away_manager_id=owner_id WHERE id=v_game;
  PERFORM public.swl_v58_change_team_role('recover_games',team);
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=v_game AND home_manager_id=successor
      AND away_manager_id=owner_id AND version=1 AND balls=1) THEN
    RAISE EXCEPTION 'No se recuperó la asignación vencida';
  END IF;
  IF has_function_privilege('authenticated','public.swl_revoke_admin(uuid,uuid)','execute')
    OR has_function_privilege('anon','public.swl_v58_team_roles(uuid)','execute') THEN
    RAISE EXCEPTION 'Permisos incorrectos';
  END IF;
END $$;

ROLLBACK TO SAVEPOINT swl_v58_role_fixtures;
RELEASE SAVEPOINT swl_v58_role_fixtures;
DO $integrity$
DECLARE s record; last_used bigint; called boolean;
BEGIN
  IF EXISTS (SELECT * FROM pg_temp.swl_v58_roles_integrity EXCEPT SELECT * FROM pg_temp.swl_v58_roles_before)
    OR EXISTS (SELECT * FROM pg_temp.swl_v58_roles_before EXCEPT SELECT * FROM pg_temp.swl_v58_roles_integrity)
    OR EXISTS (SELECT FROM swl_private.team_owner) THEN
    RAISE EXCEPTION 'SWL_V58_ROLES_DATA_MISMATCH';
  END IF;
  FOR s IN SELECT * FROM pg_temp.swl_v58_sequences_before LOOP
    EXECUTE format('SELECT last_value,is_called FROM %s',s.seq) INTO last_used,called;
    IF (last_used,called) IS DISTINCT FROM (s.last_value,s.is_called) THEN
      RAISE EXCEPTION 'SWL_V58_ROLES_SEQUENCE_MISMATCH: %',s.seq;
    END IF;
  END LOOP;
  IF has_function_privilege('anon','public.swl_v58_claim_player_code(text)','EXECUTE')
    OR has_function_privilege('anon','public.swl_v58_team_roles(uuid)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v58_claim_player_code(text)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v58_change_team_role(text,uuid,text,uuid,uuid,integer)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.team_owner','UPDATE') THEN
    RAISE EXCEPTION 'SWL_V58_ROLES_PERMISSION_MISMATCH';
  END IF;
END $integrity$;
DROP VIEW pg_temp.swl_v58_roles_integrity;
COMMIT;
