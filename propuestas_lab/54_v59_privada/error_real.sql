-- Runs after the synthetic scenarios; the assembler installs versioned bodies.
DO $real_error$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
  home uuid := '10000000-0000-0000-0000-000000000001';
  away uuid := '10000000-0000-0000-0000-000000000002';
  manager uuid := '20000000-0000-0000-0000-000000000001';
  pitcher uuid := '30000000-0000-0000-0000-000000000001';
  fielder uuid := '30000000-0000-0000-0000-000000000002';
  batter uuid := '30000000-0000-0000-0000-000000000003';
  runner uuid := '30000000-0000-0000-0000-000000000004';
  batting_lineup jsonb;
  payload jsonb;
  result jsonb;
BEGIN
  INSERT INTO public.players(id,first_name,last_name)
    SELECT ('60000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,'Fixture',n::text
    FROM generate_series(1,7) n;
  SELECT jsonb_build_array(jsonb_build_object('player_id',batter),jsonb_build_object('player_id',runner))
    || jsonb_agg(jsonb_build_object('player_id',p.id) ORDER BY p.id)
    INTO batting_lineup
  FROM public.players p WHERE p.id::text LIKE '60000000-%';
  UPDATE public.swl_game_lineups SET lineup=batting_lineup
    WHERE game_id=game AND team_id=away;
  UPDATE public.swl_game_lineups SET pitcher_id=pitcher WHERE game_id=game AND team_id=home;
  UPDATE public.swl_live_games SET outs=2, bases_state='{"first":true,"second":false,"third":false}',
    swl_base_players=ARRAY[runner,NULL,NULL]::uuid[] WHERE id=game;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  payload := jsonb_build_object('p_batter_id',batter,'p_batter_base',1,'p_first_to',-2);
  BEGIN
    PERFORM public.swl_v59_record_fielding_play(game,0,'ERROR',batter,payload,
      jsonb_build_array(jsonb_build_object('player_id',fielder,'position','1B','putouts',2,'assist',false,'errors',1)));
    RAISE EXCEPTION 'El motor aceptó dos créditos de out en una jugada de un out';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
  IF (SELECT version FROM public.swl_live_games WHERE id=game) <> 0
    OR EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game)
    OR EXISTS (SELECT FROM public.swl_v56_pitching_events)
    OR EXISTS (SELECT FROM swl_private.v59_fielding_event) THEN
    RAISE EXCEPTION 'La anotación real dejó efectos parciales';
  END IF;
  result := public.swl_v59_record_fielding_play(game,0,'ERROR',batter,payload,
    jsonb_build_array(jsonb_build_object('player_id',fielder,'position','1B','putouts',1,'assist',false,'errors',1)));
  IF result->>'version' IS DISTINCT FROM '1'
    OR NOT EXISTS (SELECT FROM public.swl_live_games g WHERE g.id=game AND NOT g.is_top
      AND g.inning=1 AND g.outs=0 AND g.home_errors=1 AND g.away_hits=0)
    OR NOT EXISTS (SELECT FROM public.swl_game_events e JOIN swl_private.v59_fielding_event f ON f.event_id=e.id
      WHERE e.game_id=game AND e.event_type='ERROR' AND NOT(e.event_data ? 'fielding_credits')
      AND e.event_data->'out_runner_ids' @> jsonb_build_array(runner)
      AND f.credits @> jsonb_build_array(jsonb_build_object('player_id',fielder,'putouts',1,'errors',1))) THEN
    RAISE EXCEPTION 'La anotación real no produjo evento, media entrada y crédito esperado';
  END IF;
END;
$real_error$;
SELECT 'SWL_V59_VERSIONED_ERROR_VERIFIED';

-- Invoke the versioned closure function with prior/resulting scoreboard pairs.
-- This tests closing decisions independently from the play that generated them.
DO $real_close$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
  prior public.swl_live_games%ROWTYPE;
  scenario record;
  actual_reason text;
  actual_status text;
BEGIN
  FOR scenario IN SELECT * FROM (VALUES
    (3, 15, 0, 'FINAL', 'Súper knockout'),
    (4, 10, 0, 'FINAL', 'Knockout'),
    (6, 2, 1, 'FINAL', 'Final reglamentario'),
    (6, 2, 2, 'IN_PROGRESS', NULL),
    (7, 2, 2, 'IN_PROGRESS', NULL),
    (7, 3, 2, 'FINAL', 'Final reglamentario')
  ) AS c(inning, local_runs, visitor_runs, status, reason)
  LOOP
    UPDATE public.swl_live_games SET status='IN_PROGRESS',version=1,inning=scenario.inning,
      is_top=false, home_runs=scenario.local_runs,away_runs=scenario.visitor_runs,
      swl_finish_reason=NULL WHERE id=game RETURNING * INTO prior;
    UPDATE public.swl_live_games SET version=2,inning=scenario.inning+1,is_top=true WHERE id=game;
    PERFORM public.swl_v56_close_after_play(prior);
    SELECT g.status,g.swl_finish_reason INTO actual_status,actual_reason
    FROM public.swl_live_games g WHERE g.id=game;
    IF (actual_status,actual_reason) IS DISTINCT FROM (scenario.status,scenario.reason) THEN
      RAISE EXCEPTION 'Cierre inesperado en entrada %: % %', scenario.inning,actual_status,actual_reason;
    END IF;
  END LOOP;
END;
$real_close$;
SELECT 'SWL_V59_VERSIONED_CLOSE_VERIFIED';
