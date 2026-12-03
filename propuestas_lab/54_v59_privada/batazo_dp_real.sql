DO $batted$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
  home uuid := '10000000-0000-0000-0000-000000000001';
  away uuid := '10000000-0000-0000-0000-000000000002';
  batter uuid := '30000000-0000-0000-0000-000000000003';
  runner uuid := '30000000-0000-0000-0000-000000000004';
  pitcher uuid := '30000000-0000-0000-0000-000000000001';
  first_base uuid := '30000000-0000-0000-0000-000000000002';
  runner_third uuid := '60000000-0000-0000-0000-000000000001';
  credit jsonb := jsonb_build_array(jsonb_build_object(
    'player_id',first_base,'position','1B','putouts',1,'assist',false,'errors',0));
BEGIN
  PERFORM set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000001',true);
  INSERT INTO public.players(id,first_name,last_name)
    SELECT ('60000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,'Fixture',n::text
    FROM generate_series(1,7) n;
  UPDATE public.swl_game_lineups SET lineup=jsonb_build_array(
    jsonb_build_object('player_id',batter),jsonb_build_object('player_id',runner))
    || (SELECT jsonb_agg(jsonb_build_object('player_id',id) ORDER BY id)
        FROM public.players WHERE id::text LIKE '60000000-%')
    WHERE game_id=game AND team_id=away;
  UPDATE public.swl_game_lineups SET pitcher_id=pitcher WHERE game_id=game AND team_id=home;
  INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order) VALUES(game,away,1);
  UPDATE public.swl_live_games SET outs=1, bases_state='{"first":true,"second":false,"third":true}',
    swl_base_players=ARRAY[runner,NULL,runner_third]::uuid[] WHERE id=game;
  PERFORM public.swl_v59_record_fielding_play(game,0,'DOUBLE_PLAY',batter,
    '{"source":1,"advances":{"3":0},"third_out":"TIME"}',credit);
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=1 AND NOT is_top AND away_runs=1)
    OR NOT EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game AND version=1
      AND event_type='DOUBLE_PLAY' AND event_data->'scoring_player_ids' @> jsonb_build_array(runner_third)) THEN
    RAISE EXCEPTION 'El doble play por tiempo no registró la carrera del corredor adelantado';
  END IF;
  PERFORM public.swl_v57_undo_last_out(game,1);
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=2 AND is_top AND away_runs=0
      AND outs=1 AND swl_base_players[3]=runner_third) THEN
    RAISE EXCEPTION 'Deshacer el doble play no restauró la carrera y el corredor';
  END IF;
  PERFORM public.swl_v59_record_fielding_play(game,2,'HIT_WITH_OUT',batter,
    jsonb_build_object('p_batter_id',batter,'p_batter_base',1,'p_first_to',-2,'p_third_to',0),credit);
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=3
      AND is_top AND outs=2 AND away_runs=1 AND away_hits=1 AND swl_base_players[1]=batter)
    OR NOT EXISTS (SELECT FROM public.swl_v56_pitching_events WHERE game_id=game AND version=3
      AND pitcher_id=pitcher AND outs=1 AND hits=1)
    OR NOT EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game AND version=3
      AND event_type='HIT' AND event_data->>'out_runner_id'=runner::text) THEN
    RAISE EXCEPTION 'El hit con out no concuerda con el corredor, la carrera y el pitcheo';
  END IF;
END;
$batted$;
SELECT 'SWL_V59_LAB_BATTED_AND_ADVANCED_DP_VERIFIED';
