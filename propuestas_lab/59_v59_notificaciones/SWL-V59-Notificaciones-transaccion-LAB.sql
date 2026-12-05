BEGIN;
SET LOCAL lock_timeout='5s';
DO $check$
BEGIN
  IF to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
    OR to_regprocedure('public.swl_can_manage_roster(uuid)') IS NULL THEN
    RAISE EXCEPTION 'SWL_NOTICE_DEPENDENCIES';
  END IF;
  PERFORM recipient_user_id,challenge_id,event_type,delivered_at FROM public.swl_push_outbox LIMIT 0;
  PERFORM actor_id,action,version,game_id FROM public.swl_v57_cancel_decisions LIMIT 0;
  PERFORM home_manager_id,away_manager_id,swl_cancel_requested_by FROM public.swl_live_games LIMIT 0;
END
$check$;

CREATE TABLE swl_private.v59_notice_preferences (
  account uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  reminders boolean NOT NULL DEFAULT true,
  teams boolean NOT NULL DEFAULT true,
  players boolean NOT NULL DEFAULT true,
  games boolean NOT NULL DEFAULT true,
  push boolean NOT NULL DEFAULT false
);
CREATE TABLE swl_private.v59_notice_favorites (
  account uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  kind text CHECK(kind IN ('team','player')),
  target uuid,
  PRIMARY KEY(account,kind,target)
);
CREATE INDEX ON swl_private.v59_notice_favorites(kind,target);
CREATE TABLE swl_private.v59_notice_devices (
  token text PRIMARY KEY CHECK(length(token) BETWEEN 20 AND 4096),
  account uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id uuid NOT NULL REFERENCES auth.sessions(id) ON DELETE CASCADE,
  refreshed_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE swl_private.v59_notice_token_owners (
  token_hash text PRIMARY KEY,
  account uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id uuid NOT NULL
);
ALTER TABLE swl_private.v59_notice_token_owners ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_notice_token_owners FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE swl_private.v59_notice_inbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  event_key text NOT NULL,
  kind text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  game_id uuid,
  challenge_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  player_id uuid,
  invalidated_at timestamptz,
  UNIQUE(account,event_key)
);
CREATE UNIQUE INDEX v59_notice_active_lineup
  ON swl_private.v59_notice_inbox(account,game_id,player_id)
  WHERE kind='LINEUP' AND invalidated_at IS NULL;
CREATE INDEX ON swl_private.v59_notice_inbox(account,created_at DESC,id DESC);
CREATE TABLE swl_private.v59_notice_reminders (
  challenge uuid REFERENCES public.swl_v56_challenges(id) ON DELETE CASCADE,
  starts_at timestamptz NOT NULL,
  minutes integer CHECK(minutes IN (1440,60,15)),
  due_at timestamptz NOT NULL,
  emitted boolean NOT NULL DEFAULT false,
  PRIMARY KEY(challenge,minutes)
);
CREATE INDEX ON swl_private.v59_notice_reminders(due_at) WHERE NOT emitted;

ALTER TABLE swl_private.v59_notice_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.v59_notice_favorites ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.v59_notice_devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.v59_notice_inbox ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.v59_notice_reminders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_notice_preferences,swl_private.v59_notice_favorites,
  swl_private.v59_notice_devices,swl_private.v59_notice_inbox,swl_private.v59_notice_reminders
  FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_v59_notifications(p_action text,p_data jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
  actor uuid := auth.uid();
  prefs jsonb;
  result jsonb;
  cursor_at timestamptz;
  cursor_id uuid;
  device_session uuid := nullif(auth.jwt()->>'session_id','')::uuid;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'NOTICE_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
  CASE p_action
    WHEN 'count' THEN
      RETURN jsonb_build_object('unread',(SELECT count(*) FROM swl_private.v59_notice_inbox
        WHERE account=actor AND read_at IS NULL AND invalidated_at IS NULL));
    WHEN 'preferences' THEN
      INSERT INTO swl_private.v59_notice_preferences(account) VALUES(actor) ON CONFLICT DO NOTHING;
      UPDATE swl_private.v59_notice_preferences SET
        reminders=coalesce((p_data->>'reminders')::boolean,reminders),
        teams=coalesce((p_data->>'teams')::boolean,teams),
        players=coalesce((p_data->>'players')::boolean,players),
        games=coalesce((p_data->>'games')::boolean,games),
        push=coalesce((p_data->>'push')::boolean,push)
        WHERE account=actor;
    WHEN 'mark' THEN
      UPDATE swl_private.v59_notice_inbox SET read_at=now()
        WHERE account=actor AND id=(p_data->>'id')::uuid AND read_at IS NULL;
    WHEN 'read_all' THEN
      UPDATE swl_private.v59_notice_inbox SET read_at=now() WHERE account=actor AND read_at IS NULL AND invalidated_at IS NULL;
    WHEN 'device' THEN
      PERFORM 1 FROM auth.sessions WHERE id=device_session AND user_id=actor
        AND (not_after IS NULL OR not_after>now()) FOR UPDATE;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'NOTICE_SESSION_INVALID' USING ERRCODE='42501';
      END IF;
      IF NOT EXISTS(SELECT FROM swl_private.v59_notice_preferences WHERE account=actor AND push) THEN
        RAISE EXCEPTION 'NOTICE_PUSH_DISABLED' USING ERRCODE='42501';
      END IF;
      IF coalesce(length(p_data->>'token'),0) NOT BETWEEN 20 AND 4096 THEN
        RAISE EXCEPTION 'NOTICE_DEVICE_TOKEN_INVALID' USING ERRCODE='22023';
      END IF;
      INSERT INTO swl_private.v59_notice_token_owners(token_hash,account,session_id)
        VALUES(encode(sha256(convert_to(p_data->>'token','UTF8')),'hex'),actor,device_session)
        ON CONFLICT(token_hash) DO NOTHING;
      IF NOT EXISTS(SELECT FROM swl_private.v59_notice_token_owners
        WHERE token_hash=encode(sha256(convert_to(p_data->>'token','UTF8')),'hex')
          AND account=actor AND session_id=device_session) THEN
        RAISE EXCEPTION 'NOTICE_DEVICE_CONFLICT' USING ERRCODE='23505';
      END IF;
      INSERT INTO swl_private.v59_notice_devices(token,account,session_id)
        VALUES(p_data->>'token',actor,device_session)
        ON CONFLICT(token) DO UPDATE SET refreshed_at=now()
        WHERE v59_notice_devices.account=actor AND v59_notice_devices.session_id=device_session;
      IF NOT FOUND THEN RAISE EXCEPTION 'NOTICE_DEVICE_CONFLICT' USING ERRCODE='23505'; END IF;
      DELETE FROM swl_private.v59_notice_devices WHERE account=actor AND session_id=device_session
        AND token<>p_data->>'token';
      RETURN jsonb_build_object('registered',true);
    WHEN 'revoke_device' THEN
      DELETE FROM swl_private.v59_notice_devices WHERE account=actor AND session_id=device_session
        AND token=p_data->>'token';
      RETURN jsonb_build_object('revoked',true);
    WHEN 'favorite' THEN
      IF (p_data->>'enabled')::boolean THEN
        IF (p_data->>'kind'='team' AND EXISTS(SELECT FROM public.teams WHERE id=(p_data->>'target')::uuid))
          OR (p_data->>'kind'='player' AND swl_private.v59_fan_can_list((p_data->>'target')::uuid)) THEN
          INSERT INTO swl_private.v59_notice_favorites VALUES(actor,p_data->>'kind',(p_data->>'target')::uuid)
            ON CONFLICT DO NOTHING;
        END IF;
      ELSE
        DELETE FROM swl_private.v59_notice_favorites
          WHERE account=actor AND kind=p_data->>'kind' AND target=(p_data->>'target')::uuid;
      END IF;
      RETURN '{}'::jsonb;
    WHEN 'read' THEN
      IF p_data ? 'before' THEN
        SELECT created_at,id INTO cursor_at,cursor_id FROM swl_private.v59_notice_inbox
          WHERE account=actor AND id=(p_data->>'before')::uuid;
        IF cursor_id IS NULL THEN RAISE EXCEPTION 'NOTICE_CURSOR_INVALID'; END IF;
      END IF;
    ELSE RAISE EXCEPTION 'NOTICE_ACTION_INVALID';
  END CASE;
  SELECT to_jsonb(n)-'account' INTO prefs FROM swl_private.v59_notice_preferences n WHERE account=actor;
  WITH page AS (
    SELECT id,kind,title,body,game_id,challenge_id,created_at,read_at,invalidated_at
    FROM swl_private.v59_notice_inbox WHERE account=actor
      AND (invalidated_at IS NULL OR read_at IS NOT NULL OR EXISTS(
        SELECT FROM swl_private.v59_notice_delivery delivered
        WHERE delivered.notice=v59_notice_inbox.id AND delivered.state IN ('SENT','UNKNOWN','CLAIMED')))
      AND (cursor_id IS NULL OR (created_at,id)<(cursor_at,cursor_id))
    ORDER BY created_at DESC,id DESC LIMIT 30
  )
  SELECT jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(page) ORDER BY created_at DESC,id DESC),'[]'),
    'next',CASE WHEN count(*)=30 THEN (array_agg(id ORDER BY created_at,id))[1] END)
    INTO result FROM page;
  RETURN result || jsonb_build_object('preferences',coalesce(prefs,
    '{"reminders":true,"teams":true,"players":true,"games":true,"push":false}'::jsonb),
    'unread',(SELECT count(*) FROM swl_private.v59_notice_inbox WHERE account=actor AND read_at IS NULL AND invalidated_at IS NULL));
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_notifications(text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_notifications(text,jsonb) TO authenticated;

CREATE FUNCTION swl_private.v59_notice_emit(
  event text,notice_kind text,notice_title text,notice_body text,
  home uuid,away uuid,game uuid,challenge uuid,managers_only boolean DEFAULT false,
  target_team uuid DEFAULT NULL
) RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 WITH recipients AS (
  SELECT m.user_id AS account FROM public.team_managers m
    WHERE m.team_id IN (home,away) AND (target_team IS NULL OR m.team_id=target_team)
      AND m.status='active' AND m.starts_at<=now() AND (m.expires_at IS NULL OR m.expires_at>now())
  UNION
  SELECT a.user_id FROM public.team_admins a
    WHERE a.team_id IN (home,away) AND (target_team IS NULL OR a.team_id=target_team)
      AND a.status='active' AND a.revoked_at IS NULL
  UNION
  SELECT i.account_id FROM public.rosters r JOIN swl_private.player_identity i ON i.player_id=r.player_id
    WHERE NOT managers_only AND r.team_id IN (home,away) AND r.removed_at IS NULL
  UNION
  SELECT f.account FROM swl_private.v59_notice_favorites f
    LEFT JOIN swl_private.v59_notice_preferences p ON p.account=f.account
    WHERE NOT managers_only AND (
      (f.kind='team' AND coalesce(p.teams,true) AND f.target IN (home,away)) OR
      (f.kind='player' AND coalesce(p.players,true) AND swl_private.v59_fan_can_list(f.target)
        AND EXISTS(SELECT FROM public.swl_game_lineups l WHERE l.game_id=game AND
          (l.pitcher_id=f.target OR l.defensive_positions ? f.target::text OR
           l.lineup @> jsonb_build_array(jsonb_build_object('player_id',f.target)))))
    )
 )
 INSERT INTO swl_private.v59_notice_inbox(account,event_key,kind,title,body,game_id,challenge_id)
 SELECT r.account,event,notice_kind,notice_title,notice_body,game,challenge FROM recipients r
 LEFT JOIN swl_private.v59_notice_preferences p ON p.account=r.account
 WHERE (notice_kind<>'REMINDER' OR coalesce(p.reminders,true))
   AND (notice_kind NOT IN ('START','FINAL','OFFICIAL') OR coalesce(p.games,true))
 ON CONFLICT(account,event_key) DO NOTHING
$$;

CREATE FUNCTION swl_private.v59_notice_challenge() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF TG_OP='INSERT' THEN
   IF NEW.status='SENT' THEN
     PERFORM swl_private.v59_notice_emit(NEW.id||':sent','CHALLENGE','Nuevo reto recibido',
       'Consulta la Agenda para responder.',NEW.home_team_id,NEW.away_team_id,NEW.game_id,NEW.id,true,NEW.away_team_id);
   END IF;
 ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
   IF NEW.status='ACCEPTED' THEN
     PERFORM swl_private.v59_notice_emit(NEW.id||':accepted','CHALLENGE','Reto aceptado',
       'El rival aceptó el reto.',NEW.home_team_id,NEW.away_team_id,NEW.game_id,NEW.id,true,NEW.home_team_id);
     PERFORM swl_private.v59_notice_emit(NEW.id||':confirmed','CONFIRMED','Partido confirmado',
       'Consulta el horario en Agenda.',NEW.home_team_id,NEW.away_team_id,NEW.game_id,NEW.id);
   ELSIF NEW.status='REJECTED' THEN
     PERFORM swl_private.v59_notice_emit(NEW.id||':rejected','CHALLENGE','Reto rechazado',
       'El rival rechazó el reto.',NEW.home_team_id,NEW.away_team_id,NEW.game_id,NEW.id,true,NEW.home_team_id);
   ELSIF NEW.status='CANCELLED' AND OLD.status='ACCEPTED' THEN
     PERFORM swl_private.v59_notice_emit(coalesce(NEW.game_id,NEW.id)||':cancelled','CANCELLED','Encuentro cancelado',
       'Consulta el estado actualizado.',NEW.home_team_id,NEW.away_team_id,NEW.game_id,NEW.id);
   END IF;
 ELSIF NEW.status='ACCEPTED' AND
       (NEW.scheduled_at,NEW.stadium) IS DISTINCT FROM (OLD.scheduled_at,OLD.stadium) THEN
   PERFORM swl_private.v59_notice_emit(NEW.id||':change:'||txid_current(),'CHANGE','Cambio de programación',
       'Consulta el nuevo horario o lugar.',NEW.home_team_id,NEW.away_team_id,NEW.game_id,NEW.id);
 END IF;
 IF TG_OP='INSERT' OR NEW.status IS DISTINCT FROM OLD.status OR
     NEW.scheduled_at IS DISTINCT FROM OLD.scheduled_at THEN
   DELETE FROM swl_private.v59_notice_reminders WHERE challenge=NEW.id;
   IF NEW.status='ACCEPTED' AND NEW.scheduled_at>now() THEN
     INSERT INTO swl_private.v59_notice_reminders(challenge,starts_at,minutes,due_at)
       SELECT NEW.id,NEW.scheduled_at,m,NEW.scheduled_at-make_interval(mins=>m)
       FROM unnest(ARRAY[1440,60,15]) m WHERE NEW.scheduled_at-make_interval(mins=>m)>=now();
   END IF;
 END IF;
 RETURN NEW;
END $$;

CREATE FUNCTION swl_private.v59_notice_game() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE kind text; title text;
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status THEN
   CASE NEW.status
     WHEN 'IN_PROGRESS' THEN kind:='START'; title:='Inició el partido';
     WHEN 'FINAL' THEN kind:='FINAL'; title:='Finalizó el partido';
     WHEN 'OFFICIAL' THEN kind:='OFFICIAL'; title:='Resultado oficial disponible';
     ELSE RETURN NEW;
   END CASE;
   PERFORM swl_private.v59_notice_emit(NEW.id||':'||kind,kind,title,
     'Consulta la pizarra del encuentro.',NEW.home_team_id,NEW.away_team_id,NEW.id,NULL);
 END IF;
 RETURN NEW;
END $$;

CREATE FUNCTION swl_private.v59_notice_cancel() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE g public.swl_live_games%ROWTYPE; title text; receiver uuid;
BEGIN
 SELECT * INTO g FROM public.swl_live_games WHERE id=NEW.game_id;
 CASE NEW.action
   WHEN 'CANCEL_REQUEST' THEN title:='Solicitud de cancelación';
   WHEN 'CANCEL_REJECT' THEN title:='Cancelación rechazada';
   WHEN 'CANCEL_ACCEPT' THEN title:='Cancelación confirmada';
   ELSE RETURN NEW;
 END CASE;
 IF NEW.action='CANCEL_REQUEST' THEN
   receiver:=CASE WHEN NEW.actor_id=g.home_manager_id THEN g.away_team_id ELSE g.home_team_id END;
 END IF;
 PERFORM swl_private.v59_notice_emit(CASE WHEN NEW.action='CANCEL_ACCEPT' THEN g.id||':cancelled'
   ELSE g.id||':'||NEW.action||':'||NEW.version END,
   CASE WHEN NEW.action='CANCEL_ACCEPT' THEN 'CANCELLED' ELSE 'CANCEL_REQUEST' END,
   title,'Consulta el estado actualizado.',g.home_team_id,g.away_team_id,g.id,NULL,
   NEW.action<>'CANCEL_ACCEPT',receiver);
 RETURN NEW;
END $$;

CREATE FUNCTION public.swl_v59_notice_tick() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r record; processed integer:=0;
BEGIN
 FOR r IN SELECT n.*,c.home_team_id,c.away_team_id,c.game_id
   FROM swl_private.v59_notice_reminders n JOIN public.swl_v56_challenges c ON c.id=n.challenge
   LEFT JOIN public.swl_live_games g ON g.id=c.game_id
   WHERE NOT n.emitted AND n.due_at<=now() AND n.starts_at>now()
     AND c.status='ACCEPTED' AND c.scheduled_at=n.starts_at
     AND (c.game_id IS NULL OR g.status='SCHEDULED')
   ORDER BY n.due_at LIMIT 100 FOR UPDATE OF n SKIP LOCKED
 LOOP
   IF r.due_at >= now()-interval '5 minutes' THEN
     PERFORM swl_private.v59_notice_emit(r.challenge||':reminder:'||extract(epoch FROM r.starts_at)||':'||r.minutes,
       'REMINDER',CASE r.minutes WHEN 1440 THEN 'Partido en 24 horas' WHEN 60 THEN 'Partido en 1 hora'
         ELSE 'Partido en 15 minutos' END,'Consulta los datos de la Agenda.',
       r.home_team_id,r.away_team_id,r.game_id,r.challenge);
   END IF;
   UPDATE swl_private.v59_notice_reminders SET emitted=true WHERE challenge=r.challenge AND minutes=r.minutes;
   processed:=processed+1;
 END LOOP;
 RETURN processed;
END $$;

REVOKE ALL ON FUNCTION public.swl_v59_notice_tick() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_notice_tick() TO service_role;
REVOKE ALL ON FUNCTION swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid),
  swl_private.v59_notice_challenge(),swl_private.v59_notice_game(),swl_private.v59_notice_cancel()
  FROM PUBLIC,anon,authenticated,service_role;

CREATE TRIGGER swl_v59_notice_challenge AFTER INSERT OR UPDATE ON public.swl_v56_challenges
  FOR EACH ROW EXECUTE FUNCTION swl_private.v59_notice_challenge();
CREATE TRIGGER swl_v59_notice_game AFTER UPDATE OF status ON public.swl_live_games
  FOR EACH ROW EXECUTE FUNCTION swl_private.v59_notice_game();
CREATE TRIGGER swl_v59_notice_cancel AFTER INSERT ON public.swl_v57_cancel_decisions
  FOR EACH ROW EXECUTE FUNCTION swl_private.v59_notice_cancel();

CREATE TABLE swl_private.v59_notice_advance (
  game uuid PRIMARY KEY REFERENCES public.swl_live_games(id) ON DELETE CASCADE,
  requester uuid NOT NULL REFERENCES auth.users(id),
  expected_start timestamptz NOT NULL,
  revision integer NOT NULL DEFAULT 1,
  status text NOT NULL CHECK (status IN ('PENDING','ACCEPTED','REJECTED'))
);
CREATE TABLE swl_private.v59_notice_delivery (
  notice uuid REFERENCES swl_private.v59_notice_inbox(id) ON DELETE CASCADE,
  token_hash text NOT NULL,
  account uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id uuid NOT NULL,
  claimed_at timestamptz NOT NULL DEFAULT now(),
  state text NOT NULL DEFAULT 'CLAIMED' CHECK(state IN ('CLAIMED','SENT','REJECTED','UNKNOWN')),
  PRIMARY KEY(notice,token_hash)
);
ALTER TABLE swl_private.v59_notice_advance ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.v59_notice_delivery ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_notice_advance,swl_private.v59_notice_delivery FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_v59_advance(p_game uuid,p_action text DEFAULT 'read',p_revision integer DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE g public.swl_live_games%ROWTYPE; c public.swl_v56_challenges%ROWTYPE;
 a swl_private.v59_notice_advance%ROWTYPE; actor uuid:=auth.uid(); team uuid; recipient uuid;
BEGIN
 SELECT * INTO g FROM public.swl_live_games WHERE id=p_game FOR UPDATE;
 IF NOT FOUND OR actor IS NULL OR g.home_manager_id IS NULL OR g.away_manager_id IS NULL
   OR g.home_manager_id=g.away_manager_id OR actor NOT IN(g.home_manager_id,g.away_manager_id) THEN
   RAISE EXCEPTION 'ADVANCE_ACCESS_DENIED' USING ERRCODE='42501';
 END IF;
 team:=CASE WHEN actor=g.home_manager_id THEN g.home_team_id ELSE g.away_team_id END;
 IF public.swl_can_manage_roster(team) IS NOT TRUE THEN
   RAISE EXCEPTION 'ADVANCE_ACCESS_DENIED' USING ERRCODE='42501';
 END IF;
 SELECT * INTO c FROM public.swl_v56_challenges WHERE game_id=p_game AND status='ACCEPTED' FOR UPDATE;
 SELECT * INTO a FROM swl_private.v59_notice_advance WHERE game=p_game;
 IF p_action='read' THEN
   IF g.status<>'SCHEDULED' OR c.id IS NULL OR c.scheduled_at<=now() THEN RETURN '{}'::jsonb; END IF;
 ELSIF p_action IS NULL OR p_action NOT IN ('request','accept','reject') OR g.status<>'SCHEDULED'
   OR c.id IS NULL OR c.scheduled_at<=now() OR g.swl_cancel_requested_by IS NOT NULL THEN
   RAISE EXCEPTION 'ADVANCE_UNAVAILABLE';
 ELSIF p_action='request' THEN
   IF actor<>g.home_manager_id OR (a.status='PENDING' AND a.expected_start=c.scheduled_at) THEN
     RAISE EXCEPTION 'ADVANCE_UNAVAILABLE';
   END IF;
   INSERT INTO swl_private.v59_notice_advance(game,requester,expected_start,status)
     VALUES(p_game,actor,c.scheduled_at,'PENDING')
     ON CONFLICT(game) DO UPDATE SET requester=actor,expected_start=c.scheduled_at,
       revision=v59_notice_advance.revision+1,status='PENDING' RETURNING * INTO a;
   PERFORM swl_private.v59_notice_emit(p_game||':advance:'||a.revision,'ADVANCE','Solicitud de adelanto',
     'El local solicita iniciar antes del horario programado.',g.home_team_id,g.away_team_id,p_game,c.id,true,g.away_team_id);
 ELSE
   IF a.status IS DISTINCT FROM 'PENDING' OR a.expected_start IS DISTINCT FROM c.scheduled_at
      OR a.requester=actor OR p_revision IS DISTINCT FROM a.revision THEN
     RAISE EXCEPTION 'STALE_ADVANCE' USING ERRCODE='40001';
   END IF;
   UPDATE swl_private.v59_notice_advance SET status=CASE p_action WHEN 'accept' THEN 'ACCEPTED' ELSE 'REJECTED' END
     WHERE game=p_game RETURNING * INTO a;
   IF p_action='accept' THEN
     UPDATE public.swl_v56_challenges SET scheduled_at=now() WHERE id=c.id;
   END IF;
   recipient:=CASE WHEN p_action='reject' THEN g.home_team_id END;
   PERFORM swl_private.v59_notice_emit(p_game||':advance-result:'||a.revision,
     CASE WHEN p_action='accept' THEN 'ADVANCE_ACCEPTED' ELSE 'ADVANCE_REJECTED' END,
     CASE WHEN p_action='accept' THEN 'Adelanto confirmado' ELSE 'Adelanto rechazado' END,
     'Consulta el horario vigente en Agenda.',g.home_team_id,g.away_team_id,p_game,c.id,p_action='reject',recipient);
 END IF;
 RETURN jsonb_build_object('scheduled_at',c.scheduled_at,'revision',a.revision,
   'pending',coalesce(a.status='PENDING' AND a.expected_start=c.scheduled_at,false),
   'can_request',actor=g.home_manager_id,
   'can_respond',coalesce(a.status='PENDING' AND a.requester<>actor AND a.expected_start=c.scheduled_at,false));
END $$;

CREATE FUNCTION swl_private.v59_notice_start_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF OLD.status='SCHEDULED' AND NEW.status='IN_PROGRESS' AND EXISTS(
   SELECT FROM public.swl_v56_challenges WHERE game_id=OLD.id AND status='ACCEPTED' AND scheduled_at>now()
 ) THEN RAISE EXCEPTION 'SWL_EARLY_START_APPROVAL_REQUIRED'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER swl_v59_notice_start_guard BEFORE UPDATE OF status ON public.swl_live_games
 FOR EACH ROW EXECUTE FUNCTION swl_private.v59_notice_start_guard();

CREATE FUNCTION swl_private.v59_notice_selected(p_game uuid,p_player uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT EXISTS(SELECT FROM public.swl_game_lineups l WHERE l.game_id=p_game AND
   (l.pitcher_id=p_player OR l.defensive_positions ? p_player::text OR
    l.lineup @> jsonb_build_array(jsonb_build_object('player_id',p_player))))
$$;

CREATE FUNCTION swl_private.v59_notice_deliverable(p_notice uuid,p_token text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT EXISTS(
   SELECT FROM swl_private.v59_notice_inbox n
   JOIN swl_private.v59_notice_preferences p ON p.account=n.account AND p.push
   JOIN swl_private.v59_notice_devices d ON d.account=n.account AND d.token=p_token
   JOIN auth.sessions a ON a.id=d.session_id AND a.user_id=d.account
   WHERE n.id=p_notice AND n.invalidated_at IS NULL AND n.read_at IS NULL
     AND n.created_at>=now()-interval '10 minutes'
     AND d.refreshed_at>=now()-interval '30 days'
     AND (a.not_after IS NULL OR a.not_after>now())
     AND NOT EXISTS(SELECT FROM public.swl_push_outbox legacy
       WHERE legacy.recipient_user_id=n.account AND legacy.challenge_id=n.challenge_id
         AND legacy.delivered_at IS NOT NULL AND (
           (n.kind='CHALLENGE' AND n.event_key LIKE '%:sent' AND legacy.event_type='CHALLENGE_RECEIVED')
           OR ((n.kind='CONFIRMED' OR (n.kind='CHALLENGE' AND n.event_key LIKE '%:accepted'))
             AND legacy.event_type='CHALLENGE_ACCEPTED')))
     AND (n.kind<>'LINEUP' OR (
       EXISTS(SELECT FROM public.swl_live_games g WHERE g.id=n.game_id AND g.status IN ('SCHEDULED','IN_PROGRESS'))
       AND EXISTS(SELECT FROM swl_private.player_identity i WHERE i.account_id=n.account AND i.player_id=n.player_id)
       AND swl_private.v59_notice_selected(n.game_id,n.player_id)))
     AND (n.game_id IS NULL OR n.kind NOT IN ('START','FINAL','OFFICIAL','ADVANCE_ACCEPTED','CHANGE','CONFIRMED')
       OR EXISTS(SELECT FROM public.swl_live_games g WHERE g.id=n.game_id AND g.status<>'CANCELLED'))
     AND (n.kind<>'REMINDER' OR (p.reminders AND EXISTS(
       SELECT FROM public.swl_v56_challenges c
       LEFT JOIN public.swl_live_games g ON g.id=c.game_id
       WHERE c.id=n.challenge_id AND c.status='ACCEPTED' AND c.scheduled_at>now()
         AND (c.game_id IS NULL OR g.status='SCHEDULED')
         AND split_part(n.event_key,':',3)=extract(epoch FROM c.scheduled_at)::text)))
 )
$$;

CREATE FUNCTION public.swl_v59_notice_claim(p_not_before timestamptz DEFAULT NULL) RETURNS TABLE(notice uuid,token text,session_id uuid,account uuid)
LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 WITH candidates AS (
   SELECT n.id,d.token,d.account,d.session_id,encode(sha256(convert_to(d.token,'UTF8')),'hex') AS digest
   FROM swl_private.v59_notice_inbox n
   JOIN swl_private.v59_notice_devices d ON d.account=n.account
   WHERE n.created_at>=greatest(now()-interval '10 minutes',p_not_before) AND n.read_at IS NULL AND n.invalidated_at IS NULL
     AND NOT EXISTS(SELECT FROM swl_private.v59_notice_delivery s WHERE s.notice=n.id AND
       s.token_hash=encode(sha256(convert_to(d.token,'UTF8')),'hex'))
     AND swl_private.v59_notice_deliverable(n.id,d.token)
   ORDER BY n.created_at,n.id,d.token LIMIT 50
 ), claimed AS (
   INSERT INTO swl_private.v59_notice_delivery(notice,token_hash,account,session_id)
     SELECT c.id,c.digest,c.account,c.session_id FROM candidates c
     ON CONFLICT DO NOTHING RETURNING notice,token_hash,swl_private.v59_notice_delivery.session_id
 )
 SELECT c.notice,d.token,c.session_id,d.account FROM claimed c
 JOIN candidates d ON d.id=c.notice AND d.digest=c.token_hash AND d.session_id=c.session_id
$$;

CREATE FUNCTION public.swl_v59_notice_authorize(p_notice uuid,p_token text,p_session uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT EXISTS(SELECT FROM swl_private.v59_notice_delivery q
   JOIN swl_private.v59_notice_devices d ON d.token=p_token
     AND d.account=q.account AND d.session_id=q.session_id
   WHERE q.notice=p_notice AND q.session_id=p_session AND q.state='CLAIMED'
     AND q.token_hash=encode(sha256(convert_to(p_token,'UTF8')),'hex')
     AND swl_private.v59_notice_deliverable(p_notice,p_token))
$$;

CREATE FUNCTION public.swl_v59_notice_ack(p_notice uuid,p_token text,p_state text,p_invalid boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF p_state IS NULL OR p_state NOT IN ('SENT','REJECTED','UNKNOWN') THEN RAISE EXCEPTION 'NOTICE_STATE_INVALID'; END IF;
 UPDATE swl_private.v59_notice_delivery SET state=p_state
   WHERE notice=p_notice AND token_hash=encode(sha256(convert_to(p_token,'UTF8')),'hex') AND state='CLAIMED';
 IF FOUND AND p_invalid THEN
   DELETE FROM swl_private.v59_notice_devices d WHERE d.token=p_token AND EXISTS(
     SELECT FROM swl_private.v59_notice_delivery q WHERE q.notice=p_notice
       AND q.token_hash=encode(sha256(convert_to(p_token,'UTF8')),'hex')
       AND q.account=d.account AND q.session_id=d.session_id);
 END IF;
END $$;

REVOKE ALL ON FUNCTION swl_private.v59_notice_start_guard(),public.swl_v59_advance(uuid,text,integer),
 public.swl_v59_notice_claim(timestamptz),public.swl_v59_notice_ack(uuid,text,text,boolean),
 public.swl_v59_notice_authorize(uuid,text,uuid),swl_private.v59_notice_selected(uuid,uuid),
 swl_private.v59_notice_deliverable(uuid,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_advance(uuid,text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swl_v59_notice_claim(timestamptz),public.swl_v59_notice_ack(uuid,text,text,boolean),
 public.swl_v59_notice_authorize(uuid,text,uuid) TO service_role;

CREATE FUNCTION swl_private.v59_notice_participation() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE affected uuid := CASE WHEN TG_OP='DELETE' THEN OLD.game_id ELSE NEW.game_id END;
BEGIN
 UPDATE swl_private.v59_notice_inbox n SET invalidated_at=now()
   WHERE n.game_id=affected AND n.kind='LINEUP' AND n.invalidated_at IS NULL
     AND NOT swl_private.v59_notice_selected(affected,n.player_id);
 IF TG_OP<>'DELETE' AND EXISTS(SELECT FROM public.swl_live_games
   WHERE id=affected AND status IN ('SCHEDULED','IN_PROGRESS')) THEN
   INSERT INTO swl_private.v59_notice_inbox(account,event_key,kind,title,body,game_id,player_id)
   SELECT i.account_id, affected||':lineup:'||gen_random_uuid(),'LINEUP','Participación confirmada',
     'Tu equipo te incluyó en su alineación.',affected,i.player_id
   FROM swl_private.player_identity i
   WHERE i.player_id=NEW.pitcher_id OR NEW.defensive_positions ? i.player_id::text
      OR NEW.lineup @> jsonb_build_array(jsonb_build_object('player_id',i.player_id))
   ON CONFLICT DO NOTHING;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION swl_private.v59_notice_participation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER swl_v59_notice_participation AFTER INSERT OR UPDATE OR DELETE ON public.swl_game_lineups
 FOR EACH ROW EXECUTE FUNCTION swl_private.v59_notice_participation();

CREATE FUNCTION swl_private.v59_notice_invalidate_cancelled() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 UPDATE swl_private.v59_notice_inbox SET invalidated_at=now()
   WHERE game_id=NEW.id AND kind IN ('LINEUP','REMINDER') AND invalidated_at IS NULL;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION swl_private.v59_notice_invalidate_cancelled() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER swl_v59_notice_invalidate_cancelled AFTER UPDATE OF status ON public.swl_live_games
 FOR EACH ROW WHEN (NEW.status='CANCELLED' AND OLD.status IS DISTINCT FROM NEW.status)
 EXECUTE FUNCTION swl_private.v59_notice_invalidate_cancelled();

INSERT INTO swl_private.v59_notice_reminders(challenge,starts_at,minutes,due_at)
SELECT c.id,c.scheduled_at,m,c.scheduled_at-make_interval(mins=>m)
FROM public.swl_v56_challenges c
LEFT JOIN public.swl_live_games g ON g.id=c.game_id
CROSS JOIN unnest(ARRAY[1440,60,15]) m
WHERE c.status='ACCEPTED' AND (c.game_id IS NULL OR g.status='SCHEDULED')
  AND c.scheduled_at-make_interval(mins=>m)>=now();

DO $permissions$
BEGIN
 IF has_function_privilege('anon','public.swl_v59_notifications(text,jsonb)','EXECUTE')
    OR EXISTS (
      SELECT FROM unnest(ARRAY['anon','authenticated']) r(role_name)
      CROSS JOIN unnest(ARRAY['public.swl_v59_notice_authorize(uuid,text,uuid)',
        'public.swl_v59_notice_tick()','public.swl_v59_notice_ack(uuid,text,text,boolean)']) f(signature)
      WHERE has_function_privilege(r.role_name,f.signature,'EXECUTE')
    )
    OR NOT has_function_privilege('service_role','public.swl_v59_notice_authorize(uuid,text,uuid)','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v59_notice_claim(timestamptz)','EXECUTE')
    OR has_table_privilege('service_role','swl_private.v59_notice_devices','SELECT,INSERT,UPDATE,DELETE')
    OR has_table_privilege('authenticated','swl_private.v59_notice_inbox','SELECT,INSERT,UPDATE,DELETE')
    OR EXISTS(SELECT FROM pg_class WHERE oid IN (
      'swl_private.v59_notice_inbox'::regclass,'swl_private.v59_notice_devices'::regclass,
      'swl_private.v59_notice_preferences'::regclass,'swl_private.v59_notice_favorites'::regclass,
      'swl_private.v59_notice_delivery'::regclass,'swl_private.v59_notice_advance'::regclass,
      'swl_private.v59_notice_reminders'::regclass,'swl_private.v59_notice_token_owners'::regclass
    ) AND NOT relrowsecurity) THEN
   RAISE EXCEPTION 'SWL_NOTICE_PERMISSION_CHECK_FAILED';
 END IF;
END
$permissions$;

COMMIT;
