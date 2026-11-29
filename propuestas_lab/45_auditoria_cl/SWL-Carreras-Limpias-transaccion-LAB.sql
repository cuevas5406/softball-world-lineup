-- SWL V5.7 / Fase 2.6. Exclusivo para la revisión e instalación autorizada en LAB.
-- Ejecutar como postgres, en una sola sesión, con interrupción ante el primer error.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, extensions;
LOCK TABLE public.swl_live_games IN ACCESS EXCLUSIVE MODE;
CREATE TEMP VIEW swl_cl_protected_related AS
SELECT g.id,
  jsonb_build_object(
    'pitcher_changes', (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r))
      FROM public.swl_v56_pitcher_changes r WHERE r.game_id=g.id),
    'runners', (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r))
      FROM public.swl_v56_runner_identity r WHERE r.game_id=g.id),
    'decisions', (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r))
      FROM public.swl_v56_match_decisions r WHERE r.game_id=g.id),
    'cancel', (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r))
      FROM public.swl_v57_cancel_decisions r WHERE r.game_id=g.id),
    'knockout', (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r))
      FROM swl_private.v57_knockout_audit r WHERE r.game_id=g.id),
    'participation', (SELECT jsonb_agg(to_jsonb(r) ORDER BY to_jsonb(r))
      FROM swl_private.v57_participation r WHERE r.game_id=g.id)
  ) AS related
FROM public.swl_live_games g
WHERE g.game_pin IN ('SWL-378859','SWL-001542','SWL-280507');
CREATE TEMP TABLE swl_cl_protected ON COMMIT DROP AS
SELECT g.id, to_jsonb(g) AS payload,
  (SELECT jsonb_agg(to_jsonb(e) ORDER BY e.version)
    FROM public.swl_game_events e WHERE e.game_id=g.id) AS history,
  (SELECT jsonb_agg(to_jsonb(u) ORDER BY u.version)
    FROM swl_private.v57_dp_undo_state u WHERE u.game_id=g.id) AS snapshots,
  (SELECT jsonb_agg(to_jsonb(l) ORDER BY l.team_id)
    FROM public.swl_game_lineups l WHERE l.game_id=g.id) AS lineups,
  (SELECT jsonb_agg(to_jsonb(t) ORDER BY t.team_id)
    FROM public.swl_game_batting_turns t WHERE t.game_id=g.id) AS turns,
  (SELECT jsonb_agg(to_jsonb(q) ORDER BY q.version,q.pitcher_id)
    FROM public.swl_v56_pitching_events q WHERE q.game_id=g.id) AS pitches,
  (SELECT r.related FROM pg_temp.swl_cl_protected_related r WHERE r.id=g.id) AS related
FROM public.swl_live_games g
WHERE g.game_pin IN ('SWL-378859','SWL-001542','SWL-280507');

DO $preflight$
DECLARE dependency record;
BEGIN
  IF current_user <> 'postgres' THEN RAISE EXCEPTION 'CL_INSTALL_ROLE_MISMATCH'; END IF;
  FOR dependency IN SELECT * FROM (VALUES
    ('public.swl_can_manage_roster(uuid)', '8e878c808a4d60fb33be72eaff189a24'),
    ('public.swl_v56_lock_batting_turn(uuid,bigint)', '2bbf21b7bbb322cd3ad52a15e9685e58'),
    ('public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)', '51928fc6375b8cbf270bf0b7ae4f5866'),
    ('public.swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb)', '6dd078c5d18ddb278db3561b3e3f29e6'),
    ('public.swl_v57_spectator_box_source(uuid)', 'f03dd17753963c9a9f6bab1db5306656')
  ) AS expected(signature, fingerprint) LOOP
    IF md5(pg_get_functiondef(to_regprocedure(dependency.signature)))
        IS DISTINCT FROM dependency.fingerprint THEN
      RAISE EXCEPTION 'CL_DEPENDENCY_CHANGED: %', dependency.signature;
    END IF;
  END LOOP;
  IF (SELECT count(*) FROM pg_temp.swl_cl_protected) <> 3
  THEN RAISE EXCEPTION 'CL_PROTECTED_GAMES_MISSING'; END IF;
  IF EXISTS (SELECT FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
    WHERE a.atttypid='public.swl_live_games'::regtype
      AND NOT a.attisdropped AND a.attnum>0 AND c.relkind IN ('r','p','m','f','c'))
  THEN RAISE EXCEPTION 'CL_ROWTYPE_DEPENDENCY'; END IF;
END;
$preflight$;

ALTER TABLE public.swl_live_games
  ADD COLUMN swl_cl_capture_enabled boolean NOT NULL DEFAULT false;
ALTER TABLE public.swl_live_games
  ALTER COLUMN swl_cl_capture_enabled SET DEFAULT true;

CREATE TABLE swl_private.v57_cl_capture (
  game_id uuid NOT NULL REFERENCES public.swl_live_games(id),
  play_version bigint NOT NULL CHECK (play_version > 0),
  revision integer NOT NULL CHECK (revision > 0),
  reviewed_at_version bigint NOT NULL CHECK (reviewed_at_version >= play_version),
  inning integer NOT NULL CHECK (inning > 0),
  is_top boolean NOT NULL,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  sources jsonb NOT NULL CHECK (jsonb_typeof(sources) = 'object'),
  facts jsonb NOT NULL CHECK (jsonb_typeof(facts) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (game_id, play_version, revision)
);
ALTER TABLE swl_private.v57_cl_capture ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v57_cl_capture FROM PUBLIC, anon, authenticated;

CREATE FUNCTION swl_private.v57_validate_cl_capture(sources jsonb, facts jsonb)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $fn$
BEGIN
  IF facts IS NULL OR jsonb_typeof(facts) <> 'object' THEN
    RAISE EXCEPTION 'CL_INVALID_EVIDENCE' USING ERRCODE='22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_each(facts) f(k,v)
    WHERE NOT (sources ? f.k)
      OR jsonb_typeof(f.v) <> 'string'
      OR (f.v #>> '{}') NOT IN ('OUT','FIRST','SECOND','THIRD','SCORED')
      OR (f.k='0' AND (f.v #>> '{}')='SCORED')
      OR (f.k IN ('2','3') AND (f.v #>> '{}')='FIRST')
      OR (f.k='3' AND (f.v #>> '{}')='SECOND')
  ) OR EXISTS (
    SELECT 1 FROM jsonb_each_text(facts) f(k,v)
    WHERE f.v IN ('FIRST','SECOND','THIRD')
    GROUP BY f.v HAVING count(*) > 1
  ) THEN RAISE EXCEPTION 'CL_INVALID_EVIDENCE' USING ERRCODE='22023'; END IF;
END;
$fn$;
REVOKE ALL ON FUNCTION swl_private.v57_validate_cl_capture(jsonb,jsonb)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.swl_v57_defensive_error_with_cl(
  p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid, p_data jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE
  prior public.swl_live_games;
  result jsonb;
  sources jsonb;
  facts jsonb := p_data->'cl_evidence';
BEGIN
  -- La RPC vigente conserva las reglas deportivas y verifica el turno.
  prior := public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
  IF NOT prior.swl_cl_capture_enabled
    OR prior.game_pin IN ('SWL-378859','SWL-001542','SWL-280507')
  THEN RAISE EXCEPTION 'CL_CAPTURE_DISABLED' USING ERRCODE='42501'; END IF;
  sources := jsonb_build_object('0',p_batter_id);
  FOR i IN 1..3 LOOP
    IF prior.swl_base_players[i] IS NOT NULL
      AND p_data->>(ARRAY['p_first_to','p_second_to','p_third_to'])[i] IS DISTINCT FROM i::text
    THEN sources := sources || jsonb_build_object(i::text,prior.swl_base_players[i]); END IF;
  END LOOP;
  PERFORM swl_private.v57_validate_cl_capture(sources,facts);
  result := public.swl_v57_defensive_error(
    p_game_id,p_expected_version,p_action,p_batter_id,p_data-'cl_evidence'
  );
  INSERT INTO swl_private.v57_cl_capture
      (game_id,play_version,revision,reviewed_at_version,inning,is_top,actor_id,sources,facts)
    VALUES (prior.id,prior.version+1,1,prior.version+1,prior.inning,prior.is_top,
      (SELECT auth.uid()),sources,facts);
  RETURN result;
END;
$fn$;

CREATE FUNCTION public.swl_v57_review_cl_evidence(
  p_game_id uuid, p_game_version bigint, p_play_version bigint,
  p_expected_revision integer, p_facts jsonb
) RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE
  g public.swl_live_games;
  saved swl_private.v57_cl_capture;
  team uuid;
  actor uuid := auth.uid();
BEGIN
  SELECT a.* INTO g FROM public.swl_live_games a WHERE a.id=p_game_id FOR UPDATE;
  IF NOT FOUND OR NOT g.swl_cl_capture_enabled OR actor IS NULL
    OR g.game_pin IN ('SWL-378859','SWL-001542','SWL-280507')
    OR g.status NOT IN ('IN_PROGRESS','FINAL')
  THEN RAISE EXCEPTION 'CL_REVIEW_DENIED' USING ERRCODE='42501'; END IF;
  SELECT a.* INTO saved FROM swl_private.v57_cl_capture a
  WHERE a.game_id=p_game_id AND a.play_version=p_play_version
  ORDER BY a.revision DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'CL_EVIDENCE_NOT_FOUND' USING ERRCODE='22023'; END IF;
  team := CASE WHEN saved.is_top THEN g.away_team_id ELSE g.home_team_id END;
  IF actor IS DISTINCT FROM (CASE WHEN saved.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
    OR public.swl_can_manage_roster(team) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CL_REVIEW_DENIED' USING ERRCODE='42501'; END IF;
  IF g.version IS DISTINCT FROM p_game_version
    OR saved.revision IS DISTINCT FROM p_expected_revision
  THEN RAISE EXCEPTION 'CL_REVIEW_STALE' USING ERRCODE='40001'; END IF;
  IF EXISTS (
    SELECT 1 FROM public.swl_game_events e WHERE e.game_id=g.id
    AND e.event_data->>'reverts_version'=saved.play_version::text
    AND e.event_type='UNDO_OUT'
  ) THEN RAISE EXCEPTION 'CL_PLAY_REVERTED' USING ERRCODE='22023'; END IF;
  IF NOT EXISTS (SELECT FROM public.swl_game_events e WHERE e.game_id=g.id
        AND e.version=saved.play_version AND e.event_type='ERROR')
  THEN RAISE EXCEPTION 'CL_ONLY_DEFENSIVE_ERROR_REVIEW' USING ERRCODE='22023'; END IF;
  PERFORM swl_private.v57_validate_cl_capture(saved.sources,p_facts);
  INSERT INTO swl_private.v57_cl_capture
    (game_id,play_version,revision,reviewed_at_version,inning,is_top,actor_id,sources,facts)
  VALUES (saved.game_id,saved.play_version,saved.revision+1,g.version,saved.inning,
    saved.is_top,actor,saved.sources,p_facts);
  RETURN saved.revision+1;
END;
$fn$;

CREATE FUNCTION public.swl_v57_cl_evidence(p_game_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE
  g public.swl_live_games;
  actor uuid := auth.uid();
BEGIN
  SELECT a.* INTO g FROM public.swl_live_games a WHERE a.id=p_game_id;
  IF NOT FOUND OR actor IS NULL OR NOT g.swl_cl_capture_enabled
    OR (actor IS DISTINCT FROM g.home_manager_id AND actor IS DISTINCT FROM g.away_manager_id)
    OR public.swl_can_manage_roster(
      CASE WHEN actor=g.home_manager_id THEN g.home_team_id ELSE g.away_team_id END
    ) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CL_REVIEW_DENIED' USING ERRCODE='42501'; END IF;
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object('play_version',s.play_version,'revision',s.revision,
      'inning',s.inning,'is_top',s.is_top,'sources',s.sources,'facts',s.facts,
      'stale', EXISTS (
        SELECT 1 FROM public.swl_game_events e WHERE e.game_id=g.id
          AND e.event_type='UNDO_OUT' AND e.inning=s.inning AND e.is_top=s.is_top
          AND e.version>s.reviewed_at_version
      )) ORDER BY s.play_version)
    FROM (
      SELECT DISTINCT ON (a.play_version) a.* FROM swl_private.v57_cl_capture a
      WHERE a.game_id=g.id AND a.is_top=(actor=g.away_manager_id)
        AND EXISTS (SELECT FROM public.swl_game_events e WHERE e.game_id=a.game_id
          AND e.version=a.play_version AND e.event_type='ERROR')
      ORDER BY a.play_version,a.revision DESC
    ) s
    WHERE NOT EXISTS (
      SELECT 1 FROM public.swl_game_events e WHERE e.game_id=g.id
        AND e.event_type='UNDO_OUT' AND e.event_data->>'reverts_version'=s.play_version::text
    )
  ),'[]'::jsonb);
END;
$fn$;

REVOKE ALL ON FUNCTION public.swl_v57_defensive_error_with_cl(uuid,bigint,text,uuid,jsonb),
  public.swl_v57_review_cl_evidence(uuid,bigint,bigint,integer,jsonb),
  public.swl_v57_cl_evidence(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v57_defensive_error_with_cl(uuid,bigint,text,uuid,jsonb),
  public.swl_v57_review_cl_evidence(uuid,bigint,bigint,integer,jsonb),
  public.swl_v57_cl_evidence(uuid) TO authenticated;

-- Usa una misma versión deportiva para evidencia y lectura del Box Score.
CREATE TABLE swl_private.v57_cl_destinations (
  game_id uuid NOT NULL REFERENCES public.swl_live_games(id),
  play_version bigint NOT NULL CHECK (play_version > 0),
  event_id text NOT NULL,
  revision integer NOT NULL CHECK (revision > 0),
  game_version bigint NOT NULL CHECK (game_version >= play_version),
  inning integer NOT NULL CHECK (inning > 0),
  is_top boolean NOT NULL,
  actor_id uuid NOT NULL REFERENCES auth.users(id),
  destinations jsonb NOT NULL CHECK (jsonb_typeof(destinations)='object'),
  event_order jsonb NOT NULL CHECK (jsonb_typeof(event_order)='array'),
  force_third boolean,
  dependencies jsonb NOT NULL,
  PRIMARY KEY (game_id,play_version,revision)
);
ALTER TABLE swl_private.v57_cl_destinations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v57_cl_destinations FROM PUBLIC, anon, authenticated;

CREATE FUNCTION swl_private.v57_cl_dependencies(
  p_game uuid,p_inning integer,p_top boolean,p_play bigint,p_at bigint
) RETURNS jsonb LANGUAGE sql STABLE SET search_path='' AS $fn$
  SELECT jsonb_build_object(
    'events',coalesce((SELECT jsonb_agg(jsonb_build_array(e.id,e.version,md5(e.event_data::text)) ORDER BY e.version,e.id)
      FROM public.swl_game_events e WHERE e.game_id=p_game
      AND e.inning=p_inning AND e.is_top=p_top AND e.version<p_play),'[]'::jsonb),
    'undo',coalesce((SELECT jsonb_agg(e.version ORDER BY e.version)
      FROM public.swl_game_events e WHERE e.game_id=p_game
      AND e.event_type='UNDO_OUT' AND e.version<=p_at
      AND (e.event_data->>'reverts_version') ~ '^[0-9]+$'
      AND EXISTS (SELECT 1 FROM public.swl_game_events x WHERE x.game_id=p_game
        AND x.inning=p_inning AND x.is_top=p_top AND x.version<=p_play
        AND x.version::text=e.event_data->>'reverts_version')),'[]'::jsonb),
    'facts',coalesce((SELECT jsonb_object_agg(q.play_version,q.rev) FROM
      (SELECT a.play_version,max(a.revision) rev FROM swl_private.v57_cl_capture a
       WHERE a.game_id=p_game AND a.inning=p_inning AND a.is_top=p_top
         AND a.play_version<p_play AND a.reviewed_at_version<=p_at GROUP BY a.play_version) q),'{}'::jsonb),
    'destinations',coalesce((SELECT jsonb_object_agg(q.play_version,q.rev) FROM
      (SELECT a.play_version,max(a.revision) rev FROM swl_private.v57_cl_destinations a
       WHERE a.game_id=p_game AND a.inning=p_inning AND a.is_top=p_top
         AND a.play_version<p_play AND a.game_version<=p_at GROUP BY a.play_version) q),'{}'::jsonb)
  );
$fn$;
REVOKE ALL ON FUNCTION swl_private.v57_cl_dependencies(uuid,integer,boolean,bigint,bigint)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.swl_v57_review_cl_destinations(
  p_game_id uuid,p_game_version bigint,p_play_version bigint,p_expected_revision integer,
  p_destinations jsonb,p_order jsonb,p_force_third boolean
) RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
DECLARE
  g public.swl_live_games;
  target public.swl_game_events;
  actor uuid := auth.uid();
  next_revision integer;
BEGIN
  SELECT a.* INTO g FROM public.swl_live_games a WHERE a.id=p_game_id FOR UPDATE;
  IF NOT FOUND OR actor IS NULL OR NOT g.swl_cl_capture_enabled
    OR g.status NOT IN ('IN_PROGRESS','FINAL')
    OR g.game_pin IN ('SWL-378859','SWL-001542','SWL-280507')
    OR (actor IS DISTINCT FROM g.home_manager_id AND actor IS DISTINCT FROM g.away_manager_id)
  THEN RAISE EXCEPTION 'CL_REVIEW_DENIED' USING ERRCODE='42501'; END IF;
  SELECT e.* INTO target FROM public.swl_game_events e
    WHERE e.game_id=g.id AND e.version=p_play_version AND e.event_type='HIT';
  IF NOT FOUND OR target.event_data->>'batter_id' IS NULL
    OR actor IS DISTINCT FROM (CASE WHEN target.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
    OR public.swl_can_manage_roster(target.batting_team_id) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'CL_REVIEW_DENIED' USING ERRCODE='42501'; END IF;
  IF EXISTS (SELECT FROM public.swl_game_events u WHERE u.game_id=g.id
    AND u.event_type='UNDO_OUT' AND u.event_data->>'reverts_version'=target.version::text)
  THEN RAISE EXCEPTION 'CL_PLAY_REVERTED' USING ERRCODE='22023'; END IF;
  SELECT coalesce(max(d.revision),0)+1 INTO next_revision FROM swl_private.v57_cl_destinations d
    WHERE d.game_id=g.id AND d.play_version=target.version;
  IF g.version IS DISTINCT FROM p_game_version
    OR next_revision-1 IS DISTINCT FROM p_expected_revision
  THEN RAISE EXCEPTION 'CL_REVIEW_STALE' USING ERRCODE='40001'; END IF;

  IF jsonb_typeof(p_destinations) IS DISTINCT FROM 'object'
    OR jsonb_typeof(p_order) IS DISTINCT FROM 'array'
    OR NOT (p_destinations ? (target.event_data->>'batter_id'))
  THEN RAISE EXCEPTION 'CL_DESTINATIONS_INVALID' USING ERRCODE='22023'; END IF;
  IF (SELECT count(*) FROM jsonb_object_keys(p_destinations)) NOT BETWEEN 2 AND 4
    OR (SELECT count(*) FROM jsonb_object_keys(p_destinations)) <> jsonb_array_length(p_order)
    OR EXISTS (SELECT FROM jsonb_array_elements_text(p_order) ids(id)
      WHERE NOT p_destinations ? ids.id GROUP BY ids.id)
    OR (SELECT count(DISTINCT ids.id) FROM jsonb_array_elements_text(p_order) ids(id))
      <> jsonb_array_length(p_order)
    OR EXISTS (SELECT FROM jsonb_each(p_destinations) d(id,base)
      WHERE jsonb_typeof(d.base)<>'number' OR d.base::text !~ '^[0-4]$'
        OR (d.id<>target.event_data->>'batter_id' AND NOT EXISTS (
          SELECT FROM public.swl_game_events e WHERE e.game_id=g.id
            AND e.version<target.version AND e.inning=target.inning AND e.is_top=target.is_top
            AND d.id IN (e.event_data->>'batter_id',e.event_data->>'incoming_player_id',
                         e.event_data->>'runner_id',e.event_data->>'player_id')
            AND NOT EXISTS (SELECT FROM public.swl_game_events u WHERE u.game_id=g.id
              AND u.event_type='UNDO_OUT' AND u.event_data->>'reverts_version'=e.version::text)
        )))
    OR EXISTS (SELECT FROM jsonb_each_text(p_destinations) d(id,base)
      WHERE d.base IN ('1','2','3') GROUP BY d.base HAVING count(*)>1)
  THEN RAISE EXCEPTION 'CL_DESTINATIONS_INVALID' USING ERRCODE='22023'; END IF;
  INSERT INTO swl_private.v57_cl_destinations
    (game_id,play_version,event_id,revision,game_version,inning,is_top,actor_id,
     destinations,event_order,force_third,dependencies)
  VALUES(g.id,target.version,target.id::text,next_revision,g.version,target.inning,target.is_top,
    actor,p_destinations,p_order,p_force_third,
    swl_private.v57_cl_dependencies(g.id,target.inning,target.is_top,target.version,g.version));
  RETURN next_revision;
END;
$fn$;
REVOKE ALL ON FUNCTION public.swl_v57_review_cl_destinations(uuid,bigint,bigint,integer,jsonb,jsonb,boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v57_review_cl_destinations(uuid,bigint,bigint,integer,jsonb,jsonb,boolean)
  TO authenticated;

CREATE FUNCTION public.swl_v57_cl_box_evidence(p_game_id uuid, p_version bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
  SELECT (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'version',s.play_version,'sources',s.sources,'facts',s.facts,
      'passed_ball', EXISTS (SELECT FROM public.swl_game_events e
        WHERE e.game_id=s.game_id AND e.version=s.play_version AND e.event_type='RUNNER_MOVE')
    ) ORDER BY s.play_version),'[]'::jsonb)
  FROM (
    SELECT DISTINCT ON (a.play_version) a.*
    FROM swl_private.v57_cl_capture a
    JOIN public.swl_live_games g ON g.id=a.game_id
    WHERE (SELECT auth.uid()) IS NOT NULL
      AND a.game_id=p_game_id AND a.reviewed_at_version<=p_version
      AND g.version>=p_version AND g.swl_cl_capture_enabled
      AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL')
      AND g.game_pin NOT IN ('SWL-378859','SWL-001542','SWL-280507')
    ORDER BY a.play_version,a.revision DESC
  ) s
  WHERE NOT EXISTS (
    SELECT 1 FROM public.swl_game_events e WHERE e.game_id=s.game_id
      AND e.event_type='UNDO_OUT' AND e.version<=p_version
      AND (e.event_data->>'reverts_version'=s.play_version::text
        OR (e.version>s.reviewed_at_version AND e.inning=s.inning AND e.is_top=s.is_top))
  )) || coalesce((
    SELECT jsonb_agg(jsonb_build_object('version',d.play_version,'cl_errorless',
      jsonb_build_object('revision',d.revision,
        'destinations',CASE WHEN d.dependencies=swl_private.v57_cl_dependencies(
            d.game_id,d.inning,d.is_top,d.play_version,p_version)
          THEN d.destinations ELSE '{}'::jsonb END,
        'order',d.event_order,'force_third_out',d.force_third)) ORDER BY d.play_version)
    FROM (
      SELECT DISTINCT ON (r.play_version) r.*
      FROM swl_private.v57_cl_destinations r
      JOIN public.swl_live_games g ON g.id=r.game_id
      JOIN public.swl_game_events e ON e.game_id=r.game_id
        AND e.version=r.play_version AND e.id::text=r.event_id
      WHERE (SELECT auth.uid()) IS NOT NULL AND g.swl_cl_capture_enabled
        AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL')
        AND g.game_pin NOT IN ('SWL-378859','SWL-001542','SWL-280507')
        AND r.game_id=p_game_id AND r.game_version<=p_version AND p_version<=g.version
      ORDER BY r.play_version,r.revision DESC
    ) d
    WHERE NOT EXISTS (SELECT FROM public.swl_game_events u WHERE u.game_id=d.game_id
      AND u.event_type='UNDO_OUT' AND u.version<=p_version
      AND u.event_data->>'reverts_version'=d.play_version::text)
  ),'[]'::jsonb);
$fn$;
REVOKE ALL ON FUNCTION public.swl_v57_cl_box_evidence(uuid,bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v57_cl_box_evidence(uuid,bigint) TO authenticated;

CREATE FUNCTION public.swl_v57_passed_ball_with_cl(
  p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid, p_data jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE
  prior public.swl_live_games;
  source integer;
  runner uuid;
BEGIN
  prior := public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
  IF NOT prior.swl_cl_capture_enabled OR prior.game_pin IN ('SWL-378859','SWL-001542','SWL-280507')
  THEN RAISE EXCEPTION 'CL_CAPTURE_DISABLED' USING ERRCODE='42501'; END IF;
  IF p_action IS DISTINCT FROM 'RUNNER_MOVE'
    OR p_data->>'advance_cause' IS DISTINCT FROM 'PASSED_BALL'
    OR coalesce(p_data->>'source','') !~ '^[1-3]$'
  THEN RAISE EXCEPTION 'CL_INVALID_PASSED_BALL' USING ERRCODE='22023'; END IF;
  source := (p_data->>'source')::integer;
  runner := prior.swl_base_players[source];
  PERFORM public.swl_v56_special_play(p_game_id,p_expected_version,p_action,p_batter_id,p_data);
  IF NOT EXISTS (SELECT FROM public.swl_game_events e
    WHERE e.game_id=prior.id AND e.version=prior.version+1 AND e.event_type='RUNNER_MOVE'
      AND e.event_data->>'runner_id'=runner::text)
  THEN RAISE EXCEPTION 'CL_PASSED_BALL_EVENT_MISSING'; END IF;
  INSERT INTO swl_private.v57_cl_capture
    (game_id,play_version,revision,reviewed_at_version,inning,is_top,actor_id,sources,facts)
  VALUES (prior.id,prior.version+1,1,prior.version+1,prior.inning,prior.is_top,
    (SELECT auth.uid()),jsonb_build_object(source::text,runner),
    jsonb_build_object(source::text,(ARRAY['FIRST','SECOND','THIRD'])[source]));
  RETURN jsonb_build_object('id',prior.id,'version',prior.version+1);
END;
$fn$;
REVOKE ALL ON FUNCTION public.swl_v57_passed_ball_with_cl(uuid,bigint,text,uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v57_passed_ball_with_cl(uuid,bigint,text,uuid,jsonb) TO authenticated;

-- Superficie de lectura para el Box Score del fanático.
CREATE OR REPLACE FUNCTION public.swl_v57_spectator_box_source(p_game_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $source$
  WITH lineups AS (
    SELECT jsonb_build_object('team_id', l.team_id, 'pitcher_id', l.pitcher_id,
      'defensive_positions', l.defensive_positions,
      'designated_hitter_id', l.designated_hitter_id,
      'lineup', (SELECT coalesce(jsonb_agg(jsonb_build_object(
        'player_id',s.slot->'player_id','order',s.slot->'order',
        'batting_order',s.slot->'batting_order','batting_role',s.slot->'batting_role')
        ORDER BY s.ord),'[]'::jsonb)
        FROM jsonb_array_elements(l.lineup) WITH ORDINALITY AS s(slot,ord))) AS data, l.team_id
    FROM public.swl_game_lineups l WHERE l.game_id=p_game_id
  ), events AS (
    SELECT e.id, e.version, jsonb_build_object('version', e.version,
             'inning', e.inning,
             'is_top', e.is_top,
             'batting_team_id', e.batting_team_id,
             'event_type', e.event_type,
       'event_data', (SELECT coalesce(jsonb_object_agg(f.key,f.value),'{}'::jsonb)
         FROM jsonb_each(CASE WHEN jsonb_typeof(e.event_data)='object'
              THEN e.event_data ELSE '{}'::jsonb END) f
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'runner_id', 'runs', 'scope', 'scoring_player_ids'))) AS data
    FROM public.swl_game_events e WHERE e.game_id=p_game_id
  ), changes AS (
    SELECT c.version, c.team_id, jsonb_build_object('version', c.version,
             'team_id', c.team_id,
             'old_pitcher_id', c.old_pitcher_id,
             'new_pitcher_id', c.new_pitcher_id) AS data
    FROM public.swl_v56_pitcher_changes c WHERE c.game_id=p_game_id
  ), pitches AS (
    SELECT p.version, p.pitcher_id, jsonb_build_object('version', p.version,
             'pitcher_id', p.pitcher_id,
             'outs', p.outs,
             'hits', p.hits,
             'walks', p.walks,
             'strikes_out', p.strikes_out,
             'pitch_count', to_jsonb(p)->'pitch_count',
             'pitch_balls', to_jsonb(p)->'pitch_balls',
             'pitch_strikes', to_jsonb(p)->'pitch_strikes',
             'pitch_in_play', to_jsonb(p)->'pitch_in_play') AS data
    FROM public.swl_v56_pitching_events p WHERE p.game_id=p_game_id
  ), player_ids AS (
    SELECT slot->>'player_id' AS id
      FROM lineups l CROSS JOIN LATERAL jsonb_array_elements(l.data->'lineup') AS slot
    UNION SELECT jsonb_object_keys(CASE
      WHEN jsonb_typeof(data->'defensive_positions')='object'
        THEN data->'defensive_positions' ELSE '{}'::jsonb END) FROM lineups
    UNION SELECT data->>'designated_hitter_id' FROM lineups
    UNION SELECT data->>'pitcher_id' FROM lineups
    UNION SELECT data->>'old_pitcher_id' FROM changes
    UNION SELECT data->>'new_pitcher_id' FROM changes
    UNION SELECT pitcher_id::text FROM pitches
    UNION SELECT data->'event_data'->>'batter_id' FROM events
    UNION SELECT data->'event_data'->>'incoming_player_id' FROM events
    UNION SELECT data->'event_data'->>'outgoing_player_id' FROM events
    UNION SELECT scorer FROM events e CROSS JOIN LATERAL jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(e.data->'event_data'->'scoring_player_ids')='array'
        THEN e.data->'event_data'->'scoring_player_ids' ELSE '[]'::jsonb END) AS scorer
  )
  SELECT jsonb_build_object(
    'game', jsonb_build_object('id', g.id,
             'game_pin', g.game_pin,
             'status', g.status,
             'created_at', g.created_at,
             'version', g.version,
             'inning', g.inning,
             'is_top', g.is_top,
             'swl_finish_reason', g.swl_finish_reason,
             'swl_regulation_innings', g.swl_regulation_innings,
             'swl_cl_capture_enabled', g.swl_cl_capture_enabled,
             'home_team_id', g.home_team_id,
             'away_team_id', g.away_team_id,
             'home_runs', g.home_runs,
             'away_runs', g.away_runs,
             'home_hits', g.home_hits,
             'away_hits', g.away_hits,
             'home_errors', g.home_errors,
             'away_errors', g.away_errors,
             'home_innings', g.home_innings,
             'away_innings', g.away_innings),
    'lineups', (SELECT coalesce(jsonb_agg(l.data ORDER BY l.team_id),'[]'::jsonb) FROM lineups l),
    'events', (SELECT coalesce(jsonb_agg(e.data ORDER BY e.version,e.id),'[]'::jsonb)
               FROM events e WHERE e.version<=g.version),
    'changes', (SELECT coalesce(jsonb_agg(c.data ORDER BY c.version,c.team_id),'[]'::jsonb)
                FROM changes c WHERE c.version<=g.version),
    'pitches', (SELECT coalesce(jsonb_agg(p.data ORDER BY p.version,p.pitcher_id),'[]'::jsonb)
                FROM pitches p WHERE p.version<=g.version),
    'players', (SELECT coalesce(jsonb_agg(jsonb_build_object('id',p.id,
      'first_name',p.first_name,'last_name',p.last_name,'jersey_number',p.jersey_number) ORDER BY p.id),'[]'::jsonb)
      FROM player_ids i JOIN public.players p ON p.id=CASE
        WHEN i.id ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN i.id::uuid END)
  )
  FROM public.swl_live_games g
  WHERE g.id=p_game_id AND (SELECT auth.uid()) IS NOT NULL
    AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL');
$source$;

SAVEPOINT cl_tests;
DO $tests$
BEGIN
  PERFORM swl_private.v57_validate_cl_capture('{"0":"b","2":"r"}','{}');
  PERFORM swl_private.v57_validate_cl_capture('{"0":"b","2":"r"}','{"0":"OUT","2":"SECOND"}');
  BEGIN
    PERFORM swl_private.v57_validate_cl_capture('{"0":"b","2":"r"}','{"1":"OUT"}');
    RAISE EXCEPTION 'CL_TEST_ACCEPTED_ABSENT_RUNNER';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  BEGIN
    PERFORM swl_private.v57_validate_cl_capture('{"0":"b","2":"r"}','{"0":"THIRD","2":"THIRD"}');
    RAISE EXCEPTION 'CL_TEST_ACCEPTED_SHARED_BASE';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  IF has_function_privilege('anon','public.swl_v57_cl_box_evidence(uuid,bigint)','EXECUTE')
    OR has_function_privilege('anon','public.swl_v57_cl_evidence(uuid)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.v57_cl_capture','SELECT')
    OR has_function_privilege('anon','public.swl_v57_review_cl_destinations(uuid,bigint,bigint,integer,jsonb,jsonb,boolean)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.v57_cl_destinations','INSERT')
    OR has_table_privilege('authenticated','swl_private.v57_cl_capture','INSERT')
  THEN RAISE EXCEPTION 'CL_TEST_PERMISSION_LEAK'; END IF;
END;
$tests$;
ROLLBACK TO SAVEPOINT cl_tests;
RELEASE SAVEPOINT cl_tests;

DO $verify$
BEGIN
  IF EXISTS (
    SELECT FROM pg_temp.swl_cl_protected p
    LEFT JOIN public.swl_live_games g ON g.id=p.id
    WHERE (to_jsonb(g)-'swl_cl_capture_enabled') IS DISTINCT FROM p.payload
      OR g.swl_cl_capture_enabled IS DISTINCT FROM false
      OR (SELECT r.related FROM pg_temp.swl_cl_protected_related r WHERE r.id=p.id)
          IS DISTINCT FROM p.related
      OR (SELECT jsonb_agg(to_jsonb(e) ORDER BY e.version)
          FROM public.swl_game_events e WHERE e.game_id=p.id) IS DISTINCT FROM p.history
      OR (SELECT jsonb_agg(to_jsonb(u) ORDER BY u.version)
          FROM swl_private.v57_dp_undo_state u WHERE u.game_id=p.id) IS DISTINCT FROM p.snapshots
      OR (SELECT jsonb_agg(to_jsonb(l) ORDER BY l.team_id)
          FROM public.swl_game_lineups l WHERE l.game_id=p.id) IS DISTINCT FROM p.lineups
      OR (SELECT jsonb_agg(to_jsonb(t) ORDER BY t.team_id)
          FROM public.swl_game_batting_turns t WHERE t.game_id=p.id) IS DISTINCT FROM p.turns
      OR (SELECT jsonb_agg(to_jsonb(q) ORDER BY q.version,q.pitcher_id)
          FROM public.swl_v56_pitching_events q WHERE q.game_id=p.id) IS DISTINCT FROM p.pitches
  ) THEN RAISE EXCEPTION 'CL_PROTECTED_GAME_CHANGED'; END IF;
END;
$verify$;

DROP VIEW pg_temp.swl_cl_protected_related;
COMMIT;
