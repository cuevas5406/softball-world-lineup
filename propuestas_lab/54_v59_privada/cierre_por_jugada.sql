-- The scoreboard begins one play before the boundary. The production RPC
-- records the play, updates the inning totals and decides whether to close.
CREATE FUNCTION pg_temp.swl_case_close(p_inning integer,p_prior_runs integer,p_reason text)
RETURNS void LANGUAGE plpgsql AS $case$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
  manager uuid := '20000000-0000-0000-0000-000000000002';
  runner uuid := '30000000-0000-0000-0000-000000000001';
  away uuid := '10000000-0000-0000-0000-000000000002';
BEGIN
  PERFORM set_config('request.jwt.claim.sub',manager::text,true);
  UPDATE public.swl_live_games SET inning=p_inning,is_top=false,
    outs=CASE WHEN p_reason IS NULL THEN 2 ELSE 0 END,
    home_runs=p_prior_runs,away_runs=CASE WHEN p_reason IS NULL THEN p_prior_runs ELSE 0 END,
    home_innings=jsonb_build_array(p_prior_runs),
    away_innings=jsonb_build_array(CASE WHEN p_reason IS NULL THEN p_prior_runs ELSE 0 END),
    bases_state='{"first":false,"second":false,"third":true}',
    swl_base_players=ARRAY[NULL,NULL,runner]::uuid[],swl_allow_roster_ghost=true
    WHERE id=game;
  IF p_reason IS NOT NULL THEN
    PERFORM public.swl_v56_special_play(game,0,'RUNNER_MOVE',NULL,'{"source":3,"destination":0}');
    IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=1
        AND status='FINAL' AND swl_finish_reason=p_reason AND home_runs=p_prior_runs+1
        AND home_innings->>(p_inning-1)='1') THEN
      RAISE EXCEPTION 'Cierre no activado por la carrera de la entrada %',p_inning;
    END IF;
    RETURN;
  END IF;
  PERFORM public.swl_v56_special_play(game,0,'RUNNER_OUT',NULL,'{"source":3,"destination":0}');
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=1
       AND status='IN_PROGRESS' AND inning=p_inning+1 AND is_top AND outs=0 AND home_runs=away_runs) THEN
    RAISE EXCEPTION 'El empate reglamentario no abrió una entrada extra';
  END IF;
  INSERT INTO public.rosters(team_id,player_id) VALUES(away,runner);
  PERFORM set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000001',true);
  PERFORM public.swl_v56_special_play(game,1,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
  IF NOT EXISTS (SELECT FROM public.swl_live_games WHERE id=game AND version=2
       AND swl_ghost_player=runner AND swl_base_players[2]=runner) THEN
    RAISE EXCEPTION 'No se registró el corredor fantasma de la séptima';
  END IF;
END;
$case$;

SAVEPOINT super_from_play;
SELECT pg_temp.swl_case_close(3,14,'Súper knockout');
ROLLBACK TO SAVEPOINT super_from_play;
SAVEPOINT ko_from_play;
SELECT pg_temp.swl_case_close(4,9,'Knockout');
ROLLBACK TO SAVEPOINT ko_from_play;
SAVEPOINT extras_from_play;
SELECT pg_temp.swl_case_close(6,1,NULL);
ROLLBACK TO SAVEPOINT extras_from_play;
SELECT 'SWL_V59_LAB_CLOSE_FROM_PLAY_VERIFIED';
