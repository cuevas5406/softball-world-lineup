BEGIN;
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
COMMIT;
