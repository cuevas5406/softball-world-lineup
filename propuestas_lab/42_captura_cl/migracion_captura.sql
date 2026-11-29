-- PROPUESTA PARCIAL. No ejecutar en LAB ni en producción.
-- El COMMIT de una futura versión instalable requiere pruebas PostgreSQL.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.swl_live_games IN ACCESS EXCLUSIVE MODE;
CREATE TEMP TABLE swl_cl_protected ON COMMIT DROP AS
SELECT g.id, to_jsonb(g) AS payload
FROM public.swl_live_games g
WHERE g.game_pin IN ('SWL-378859','SWL-001542','SWL-280507');

DO $preflight$
BEGIN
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
  IF has_function_privilege('anon','public.swl_v57_cl_evidence(uuid)','EXECUTE')
    OR has_table_privilege('authenticated','swl_private.v57_cl_capture','SELECT')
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
  ) THEN RAISE EXCEPTION 'CL_PROTECTED_GAME_CHANGED'; END IF;
END;
$verify$;

-- Negativa por defecto durante la revisión: no hay instalación autorizable
-- hasta que se integre la proyección oficial y se superen los casos de LAB.
ROLLBACK;
