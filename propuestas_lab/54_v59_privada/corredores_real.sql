-- Exact LAB bodies, executed exclusively on isolated fixture rows.
DO $runner_play$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
  home uuid := '10000000-0000-0000-0000-000000000001';
  away uuid := '10000000-0000-0000-0000-000000000002';
  manager uuid := '20000000-0000-0000-0000-000000000001';
  other_manager uuid := '20000000-0000-0000-0000-000000000002';
  runner uuid := '30000000-0000-0000-0000-000000000004';
  batter uuid := '30000000-0000-0000-0000-000000000003';
  shortstop uuid := '30000000-0000-0000-0000-000000000001';
  reserve uuid := '60000000-0000-0000-0000-000000000008';
  box_score jsonb;
  stats_page jsonb;
  first_base uuid := '30000000-0000-0000-0000-000000000002';
BEGIN
  INSERT INTO public.players(id,first_name,last_name)
    SELECT ('60000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,'Fixture',n::text
    FROM generate_series(1,7) n;
  UPDATE public.swl_game_lineups SET lineup=jsonb_build_array(
    jsonb_build_object('player_id',batter),jsonb_build_object('player_id',runner))
    || (SELECT jsonb_agg(jsonb_build_object('player_id',id) ORDER BY id)
        FROM public.players WHERE id::text LIKE '60000000-%')
    WHERE game_id=game AND team_id=away;
  UPDATE public.swl_game_lineups SET pitcher_id=shortstop WHERE game_id=game AND team_id=home;
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  UPDATE public.swl_live_games SET bases_state='{"first":true,"second":false,"third":false}',
    swl_base_players=ARRAY[runner,NULL,NULL]::uuid[] WHERE id=game;
  PERFORM public.swl_v56_special_play(game,0,'RUNNER_MOVE',NULL,'{"source":1,"destination":3}');
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=1
    AND swl_base_players[3]=runner AND away_runs=0) THEN
    RAISE EXCEPTION 'El avance real no conservó al corredor';
  END IF;
  PERFORM public.swl_v59_record_fielding_play(game,1,'ERROR',batter,
    jsonb_build_object('p_batter_id',batter,'p_batter_base',1,'p_third_to',0),
    jsonb_build_array(jsonb_build_object('player_id',first_base,'position','1B','putouts',0,'assist',false,'errors',1)));
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=2
    AND away_runs=1 AND away_innings='[1]' AND away_hits=0 AND home_errors=1)
    OR NOT EXISTS (SELECT FROM public.swl_game_events e JOIN swl_private.v59_fielding_event f ON f.event_id=e.id
      WHERE e.game_id=game AND e.version=2 AND e.event_data->'scoring_player_ids' @> jsonb_build_array(runner)
      AND NOT (e.event_data ? 'fielding_credits')) THEN
    RAISE EXCEPTION 'El error real no registró la carrera y el crédito privado de forma coherente';
  END IF;
  PERFORM public.swl_v59_record_fielding_play(game,2,'RUNNER_OUT',NULL,
    '{"source":1,"destination":0}',jsonb_build_array(
      jsonb_build_object('player_id',shortstop,'position','SS','putouts',0,'assist',true,'errors',0),
      jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)));
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=3
    AND away_runs=1 AND outs=1 AND swl_base_players[1] IS NULL)
    OR NOT EXISTS (SELECT FROM public.swl_v56_pitching_events WHERE game_id=game AND version=3
      AND pitcher_id=shortstop AND outs=1 AND hits=0)
    OR NOT EXISTS (SELECT FROM public.swl_game_events e JOIN swl_private.v59_fielding_event f ON f.event_id=e.id
      WHERE e.game_id=game AND e.version=3 AND e.event_type='RUNNER_OUT'
      AND f.credits @> jsonb_build_array(jsonb_build_object('player_id',shortstop,'assist',true))) THEN
    RAISE EXCEPTION 'El out en home no produjo el out y la asistencia esperados';
  END IF;
  UPDATE public.swl_game_batting_turns SET next_order=1 WHERE game_id=game AND team_id=away;
  UPDATE public.swl_live_games SET bases_state='{"first":true,"second":false,"third":false}',
    swl_base_players=ARRAY[runner,NULL,NULL]::uuid[] WHERE id=game;
  INSERT INTO public.swl_v56_runner_identity(game_id,game_version,first_player_id) VALUES(game,3,runner);
  PERFORM public.swl_v59_record_fielding_play(game,3,'DOUBLE_PLAY',batter,
    '{"source":1}',jsonb_build_array(
      jsonb_build_object('player_id',shortstop,'position','SS','putouts',1,'assist',true,'errors',0),
      jsonb_build_object('player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0)));
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=4 AND NOT is_top AND outs=0)
    OR NOT EXISTS (SELECT FROM public.swl_v56_pitching_events WHERE game_id=game AND version=4
      AND pitcher_id=shortstop AND outs=2)
    OR NOT EXISTS (SELECT FROM swl_private.v57_dp_undo_state WHERE game_id=game AND version=4)
    OR jsonb_array_length(swl_private.v59_visible_fielding(
      (SELECT id FROM public.swl_game_events WHERE game_id=game AND version=4),game)) <> 2 THEN
    RAISE EXCEPTION 'El doble play no cerró la media entrada con los outs y el snapshot esperados';
  END IF;
  PERFORM public.swl_v57_undo_last_out(game,4);
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=5
      AND is_top AND outs=1 AND swl_base_players[1]=runner)
    OR EXISTS (SELECT FROM public.swl_v56_pitching_events WHERE game_id=game AND version=4)
    OR NOT EXISTS (SELECT FROM public.swl_v56_runner_identity WHERE game_id=game AND game_version=5 AND first_player_id=runner)
    OR NOT EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game AND version=5
      AND event_type='UNDO_OUT' AND event_data->>'reverts_version'='4')
    OR swl_private.v59_visible_fielding(
      (SELECT id FROM public.swl_game_events WHERE game_id=game AND version=4),game) <> '[]'::jsonb THEN
    RAISE EXCEPTION 'Deshacer no restauró el estado previo o siguió proyectando el crédito del doble play';
  END IF;

  INSERT INTO public.players(id,first_name,last_name) VALUES(reserve,'Reserva','Fixture');
  INSERT INTO public.rosters(team_id,player_id) VALUES(away,reserve),(home,first_base);
  UPDATE public.swl_game_lineups SET pitcher_id=batter,
    lineup=jsonb_set(lineup,'{1,order}','2') WHERE game_id=game AND team_id=away;
  PERFORM public.swl_v56_special_play(game,5,'RUNNER_REPLACE',NULL,
    jsonb_build_object('source',1,'player_id',reserve));
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=6 AND swl_base_players[1]=reserve)
    OR NOT EXISTS (SELECT FROM public.swl_game_lineups WHERE game_id=game AND team_id=away
      AND revision=1 AND lineup->1->>'player_id'=reserve::text)
    OR NOT EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game AND version=6
      AND event_type='SUBSTITUTION' AND event_data->>'incoming_player_id'=reserve::text) THEN
    RAISE EXCEPTION 'La sustitución no conservó el turno y la base del corredor';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',other_manager::text,true);
  UPDATE public.swl_game_lineups SET pitcher_bats=true,
    lineup=jsonb_build_array(jsonb_build_object('player_id',shortstop),jsonb_build_object('player_id',first_base)),
    defensive_positions=jsonb_build_object(shortstop::text,'P',first_base::text,'1B')
    WHERE game_id=game AND team_id=home;
  PERFORM public.swl_v56_change_pitcher(game,6,home,first_base);
  IF NOT EXISTS (SELECT FROM public.swl_game_lineups WHERE game_id=game AND team_id=home
      AND pitcher_id=first_base AND defensive_positions->>shortstop::text='1B'
      AND defensive_positions->>first_base::text='P' AND lineup->0->>'player_id'=shortstop::text)
    OR NOT EXISTS (SELECT FROM public.swl_v56_pitcher_changes WHERE game_id=game AND version=7
      AND old_pitcher_id=shortstop AND new_pitcher_id=first_base)
    OR NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=7 AND swl_base_players[1]=reserve) THEN
    RAISE EXCEPTION 'El cambio real de lanzador no conservó bases, posición y orden';
  END IF;

  -- El cierre se origina en una jugada real de la baja, no en una llamada directa al cierre.
  PERFORM set_config('request.jwt.claim.sub',other_manager::text,true);
  UPDATE public.swl_live_games SET inning=6,is_top=false,outs=0,home_runs=1,
    home_innings='[1,0,0,0,0]',away_innings='[1,0,0,0,0,0]',
    bases_state='{"first":false,"second":false,"third":true}',
    swl_base_players=ARRAY[NULL,NULL,runner]::uuid[] WHERE id=game;
  PERFORM public.swl_v56_special_play(game,7,'RUNNER_MOVE',NULL,'{"source":3,"destination":0}');
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND home_team_id=home AND version=8
    AND home_runs=2 AND home_innings='[1,0,0,0,0,1]' AND status='FINAL'
    AND swl_finish_reason='Final reglamentario') THEN
    RAISE EXCEPTION 'La carrera de la victoria no cerró el juego';
  END IF;
  box_score := public.swl_v59_spectator_box_source(game);
  IF box_score IS NULL
    OR NOT (box_score->'events' @> '[
      {"version":2,"event_type":"ERROR","event_data":{"runs":1}},
      {"version":4,"event_type":"DOUBLE_PLAY","event_data":{"fielding_credits":[]}},
      {"version":5,"event_type":"UNDO_OUT","event_data":{"reverts_version":4}},
      {"version":6,"event_type":"SUBSTITUTION"},
      {"version":8,"event_type":"RUNNER_MOVE","event_data":{"runs":1}}]')
    OR NOT (box_score->'changes' @> jsonb_build_array(jsonb_build_object('version',7,'new_pitcher_id',first_base)))
    OR box_score->'pitches' @> '[{"version":4}]' THEN
    RAISE EXCEPTION 'El Box Score no concuerda con las jugadas, el relevo y la reversión';
  END IF;

  -- Seed approval as an official result. This does not exercise the signing RPC.
  UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=game;
  PERFORM set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000003',true);
  PERFORM public.swl_v59_set_public_player(true);
  PERFORM set_config('request.jwt.claim.sub',other_manager::text,true);
  stats_page := public.swl_v59_public_player_stats_page(shortstop,p_represented_team_id=>home);
  IF NOT (stats_page->'games' @> jsonb_build_array(jsonb_build_object(
      'game',jsonb_build_object('id',game), 'pitches','[{"version":3,"outs":1}]'::jsonb,
      'events','[{"version":3,"event_data":{"fielding_credits":[{"assist":true}]}}]'::jsonb)))
    OR public.swl_v59_public_player_stats_page(shortstop,p_represented_team_id=>away)->'games' <> '[]'::jsonb THEN
    RAISE EXCEPTION 'El historial estadístico no conservó el crédito válido o mezcló equipos';
  END IF;
END;
$runner_play$;
SELECT 'SWL_V59_LAB_RUNNER_VERIFIED';
