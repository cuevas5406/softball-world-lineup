-- Propuesta. Ejecutar exclusivamente tras autorización.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.swl_live_games, public.swl_game_events, public.swl_game_lineups, public.swl_game_batting_turns, public.swl_v56_pitching_events, public.swl_v56_pitcher_changes, public.swl_v56_runner_identity, public.swl_v56_match_decisions, public.swl_v57_cancel_decisions, swl_private.v57_dp_undo_state, swl_private.v57_participation, swl_private.v57_knockout_audit IN SHARE MODE;
CREATE TEMP VIEW swl_v58_integrity AS
SELECT 'public.swl_live_games' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_live_games r
UNION ALL
SELECT 'public.swl_game_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_game_events r
UNION ALL
SELECT 'public.swl_game_lineups' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_game_lineups r
UNION ALL
SELECT 'public.swl_game_batting_turns' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_game_batting_turns r
UNION ALL
SELECT 'public.swl_v56_pitching_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_pitching_events r
UNION ALL
SELECT 'public.swl_v56_pitcher_changes' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_pitcher_changes r
UNION ALL
SELECT 'public.swl_v56_runner_identity' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_runner_identity r
UNION ALL
SELECT 'public.swl_v56_match_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_match_decisions r
UNION ALL
SELECT 'public.swl_v57_cancel_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v57_cancel_decisions r
UNION ALL
SELECT 'swl_private.v57_dp_undo_state' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM swl_private.v57_dp_undo_state r
UNION ALL
SELECT 'swl_private.v57_participation' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM swl_private.v57_participation r
UNION ALL
SELECT 'swl_private.v57_knockout_audit' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM swl_private.v57_knockout_audit r;
CREATE TEMP TABLE swl_v58_before ON COMMIT DROP AS SELECT * FROM pg_temp.swl_v58_integrity;

CREATE FUNCTION public.swl_v58_stats_page(
  p_team_id uuid DEFAULT NULL,
  p_before_date timestamptz DEFAULT NULL,
  p_before_id uuid DEFAULT NULL,
  p_from timestamptz DEFAULT NULL,
  p_until timestamptz DEFAULT NULL,
  p_represented_team_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  actor uuid := auth.uid();
  player uuid;
  payload jsonb;
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'STATS_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF (p_before_date IS NULL) <> (p_before_id IS NULL) THEN
    RAISE EXCEPTION 'STATS_CURSOR_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_from IS NOT NULL AND p_until IS NOT NULL AND p_from >= p_until THEN
    RAISE EXCEPTION 'STATS_PERIOD_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_team_id IS NULL THEN
    SELECT i.player_id INTO player FROM swl_private.player_identity i WHERE i.account_id = actor;
    IF NOT FOUND THEN RAISE EXCEPTION 'STATS_PLAYER_NOT_LINKED' USING ERRCODE = '42501'; END IF;
  END IF;
  WITH page AS MATERIALIZED (
    SELECT g.id,g.created_at,g.home_team_id,g.away_team_id,g.version,
           coalesce((to_jsonb(g)->>'swl_cl_capture_enabled')::boolean,false) AS capture
    FROM public.swl_live_games g
    WHERE g.status='OFFICIAL'
      AND (p_from IS NULL OR g.created_at >= p_from)
      AND (p_until IS NULL OR g.created_at < p_until)
      AND (p_represented_team_id IS NULL OR p_represented_team_id IN (g.home_team_id,g.away_team_id))
      AND (p_before_date IS NULL OR (g.created_at,g.id) < (p_before_date,p_before_id))
      AND (CASE WHEN p_team_id IS NOT NULL THEN p_team_id IN (g.home_team_id,g.away_team_id)
        ELSE
          EXISTS (SELECT FROM public.swl_game_lineups l WHERE l.game_id=g.id AND
            (l.pitcher_id=player OR l.defensive_positions ? player::text
             OR l.lineup @> jsonb_build_array(jsonb_build_object('player_id',player))))
          OR EXISTS (SELECT FROM public.swl_v56_pitching_events p
            WHERE p.game_id=g.id AND p.pitcher_id=player AND p.version<=g.version)
          OR EXISTS (SELECT FROM public.swl_v56_pitcher_changes c
            WHERE c.game_id=g.id AND c.version<=g.version AND player IN(c.old_pitcher_id,c.new_pitcher_id))
          OR EXISTS (SELECT FROM public.swl_game_events e WHERE e.game_id=g.id
            AND e.version<=g.version AND (
            e.event_data->'scoring_player_ids' ? player::text OR
            e.event_data->'out_runner_ids' ? player::text OR
            player::text IN(e.event_data->>'batter_id', e.event_data->>'runner_id',
              e.event_data->>'out_runner_id',e.event_data->>'incoming_player_id',
              e.event_data->>'outgoing_player_id', e.event_data->>'pitcher_id')))
        END)
    ORDER BY g.created_at DESC,g.id DESC
    LIMIT 6
  ), selected AS MATERIALIZED (
    SELECT * FROM page ORDER BY created_at DESC,id DESC LIMIT 5
  ), sources AS (
    SELECT s.created_at,s.id,
      public.swl_v57_spectator_box_source(s.id) ||
        jsonb_build_object('evidence',CASE WHEN s.capture
          THEN public.swl_v57_cl_box_evidence(s.id,s.version) ELSE '[]'::jsonb END) AS source
    FROM selected s
  ), team_ids AS (
    SELECT home_team_id AS id FROM selected UNION SELECT away_team_id FROM selected
  )
  SELECT jsonb_build_object(
    'player_id',player,
    'games',coalesce((SELECT jsonb_agg(source ORDER BY created_at DESC,id DESC) FROM sources),'[]'),
    'teams',coalesce((SELECT jsonb_agg(jsonb_build_object('id',t.id,'name',t.name) ORDER BY t.id)
      FROM public.teams t JOIN team_ids ids ON ids.id=t.id),'[]'),
    'next',CASE WHEN (SELECT count(*) FROM page)>5 THEN
      (SELECT jsonb_build_object('date',created_at,'id',id) FROM selected ORDER BY created_at,id LIMIT 1)
      ELSE NULL END
  ) INTO payload;
  RETURN payload;
END;
$function$;
REVOKE ALL ON FUNCTION public.swl_v58_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid) TO authenticated;

DO $verify$
BEGIN
  IF has_function_privilege('anon','public.swl_v58_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.swl_v58_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)','EXECUTE')
     OR to_regprocedure('public.swl_v57_spectator_box_source(uuid)') IS NULL
     OR to_regprocedure('public.swl_v57_cl_box_evidence(uuid,bigint)') IS NULL
  THEN RAISE EXCEPTION 'STATS_DEPENDENCIES_OR_ACL'; END IF;
END;
$verify$;
SAVEPOINT swl_v58_fixtures;
DO $tests$
DECLARE
  account uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  player uuid := gen_random_uuid();
  home uuid := gen_random_uuid();
  away uuid := gen_random_uuid();
  sample uuid;
  sample_code text;
  payload jsonb;
  cursor_date timestamptz;
  cursor_id uuid;
  first_page jsonb;
  i integer;
BEGIN
  INSERT INTO swl_private.v57_participation_gate(id) VALUES(true) ON CONFLICT DO NOTHING;
  INSERT INTO auth.users(id) VALUES(account),(outsider);
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (home,'Prueba V58 Local','Prueba','SWL-999900',account),
    (away,'Prueba V58 Visitante','Prueba','SWL-999901',outsider);
  INSERT INTO public.team_admins(team_id,user_id) VALUES(home,account);
  INSERT INTO public.players(id,universal_id,first_name,last_name)
    VALUES(player,'SWL-9999','Pelotero','Prueba');
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(account,player);
  FOR i IN 1..8 LOOP
    sample_code := 'SWL-'||(998900+i)::text;
    INSERT INTO public.swl_live_games(game_pin,status,home_team_id,away_team_id,created_by,
      home_manager_id,away_manager_id,created_at)
    VALUES(sample_code,CASE WHEN i<=6 THEN 'OFFICIAL' WHEN i=7 THEN 'CANCELLED' ELSE 'FINAL' END,
      home,away,account,account,outsider,'2026-01-01'::timestamptz)
    RETURNING id INTO sample;
    IF i<=6 THEN
      INSERT INTO public.swl_game_lineups(game_id,team_id,lineup,submitted_by)
        VALUES(sample,home,jsonb_build_array(jsonb_build_object('player_id',player,'order',1)),account);
    END IF;
  END LOOP;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',account::text,true);
  payload := public.swl_v58_stats_page();
  IF payload->>'player_id' IS DISTINCT FROM player::text
    OR jsonb_array_length(payload->'games') <> 5
    OR EXISTS (SELECT FROM jsonb_array_elements(payload->'games') AS item WHERE item->'game'->>'status'<>'OFFICIAL')
  THEN RAISE EXCEPTION 'STATS_PLAYER_PAGE_FAILED'; END IF;
  first_page := payload->'games';
  cursor_date := (payload->'next'->>'date')::timestamptz;
  cursor_id := (payload->'next'->>'id')::uuid;
  IF jsonb_array_length(public.swl_v58_stats_page(NULL,NULL,NULL,'2026-02-01'::timestamptz)->'games') <> 0
     OR jsonb_array_length(public.swl_v58_stats_page(NULL,NULL,NULL,'2026-01-01'::timestamptz,'2026-01-02'::timestamptz,home)->'games') <> 5
  THEN RAISE EXCEPTION 'STATS_FILTER_FAILED'; END IF;
  payload := public.swl_v58_stats_page(NULL,cursor_date,cursor_id);
  IF jsonb_array_length(payload->'games')<>1 OR payload->'next'<>'null'::jsonb
     OR (SELECT count(DISTINCT item->'game'->>'id')
         FROM jsonb_array_elements(first_page || (payload->'games')) AS item)<>6 THEN
    RAISE EXCEPTION 'STATS_PLAYER_CURSOR_FAILED'; END IF;
  PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
  BEGIN
    PERFORM public.swl_v58_stats_page();
    RAISE EXCEPTION 'STATS_UNLINKED_ACCESS_ALLOWED';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'STATS_PLAYER_NOT_LINKED' THEN RAISE; END IF;
  END;
  payload := public.swl_v58_stats_page(home);
  IF jsonb_array_length(payload->'games') <> 5 OR payload->'player_id' <> 'null'::jsonb
    OR payload::text LIKE '%"phone_number"%'
    OR payload::text LIKE '%"photo_path"%' THEN
    RAISE EXCEPTION 'STATS_TEAM_PROJECTION_FAILED'; END IF;
  BEGIN
    PERFORM public.swl_v58_stats_page(home,cursor_date,NULL);
    RAISE EXCEPTION 'STATS_INVALID_CURSOR_ACCEPTED';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  RESET ROLE;
  IF has_function_privilege('anon','public.swl_v58_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'STATS_ANON_ALLOWED';
  END IF;
END;
$tests$;
ROLLBACK TO SAVEPOINT swl_v58_fixtures;
RELEASE SAVEPOINT swl_v58_fixtures;
DO $integrity$
BEGIN
  IF EXISTS (SELECT * FROM pg_temp.swl_v58_integrity EXCEPT SELECT * FROM pg_temp.swl_v58_before)
     OR EXISTS (SELECT * FROM pg_temp.swl_v58_before EXCEPT SELECT * FROM pg_temp.swl_v58_integrity)
  THEN RAISE EXCEPTION 'STATS_HISTORY_CHANGED'; END IF;
END;
$integrity$;
DROP VIEW pg_temp.swl_v58_integrity;
COMMIT;
