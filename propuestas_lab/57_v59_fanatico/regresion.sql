DO $regression$
DECLARE
  g uuid := '40000000-0000-0000-0000-000000000001';
  home uuid := '10000000-0000-0000-0000-000000000001';
  away uuid := '10000000-0000-0000-0000-000000000002';
  fan uuid := '20000000-0000-0000-0000-000000000003';
  eligible uuid := '30000000-0000-0000-0000-000000000002';
  hidden uuid := '30000000-0000-0000-0000-000000000001';
  batter uuid := '30000000-0000-0000-0000-000000000003';
  reserve uuid := '30000000-0000-0000-0000-000000000004';
  payload jsonb;
BEGIN
  UPDATE public.teams SET team_code='SWL-10001' WHERE id=home;
  UPDATE public.players SET first_name='Martina',last_name='Rivera' WHERE id=eligible;
  INSERT INTO swl_private.v59_fan_adult_authorization(player_id,evidence_ref)
    VALUES(eligible,'fixture-adulto-autorizado'),(hidden,'fixture-con-revocación');
  INSERT INTO swl_private.v59_public_player(player_id,listed) VALUES(hidden,false),(batter,true);
  INSERT INTO public.rosters(team_id,player_id) VALUES(home,eligible),(home,hidden);
  UPDATE public.swl_game_lineups SET pitcher_id=eligible WHERE team_id=home AND game_id=g;
  UPDATE public.swl_game_lineups SET lineup=jsonb_build_array(
      jsonb_build_object('player_id',batter,'order',1,'batting_role','DH')),
    designated_hitter_id=batter WHERE team_id=away AND game_id=g;
  INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order) VALUES(g,away,1);
  UPDATE public.swl_live_games SET version=3, inning=2
    WHERE id=g;
  INSERT INTO public.swl_v56_runner_identity(game_id,game_version,first_player_id) VALUES(g,3,reserve);
  INSERT INTO public.swl_v56_pitcher_changes(game_id,version,team_id,old_pitcher_id,new_pitcher_id,innings_number)
    VALUES(g,2,home,hidden,eligible,2);
  INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
    VALUES(g,3,fan,away,2,true,'SUBSTITUTION',jsonb_build_object(
      'outgoing_player_id',reserve,'incoming_player_id',batter,'batting_order',1,
      'email','private@example.invalid'));
  IF has_table_privilege('authenticated','public.swl_v59_fan_game_updates','UPDATE')
    OR has_table_privilege('authenticated','swl_private.v59_fan_adult_authorization','SELECT')
    OR has_function_privilege('anon','public.swl_v59_fan_game(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'ACL inesperada';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',fan::text,true);
  SET LOCAL ROLE authenticated;
  payload := public.swl_v59_fan_game(g);
  IF payload->'game'->>'version' IS DISTINCT FROM '3'
    OR payload->'runners'->>0 IS DISTINCT FROM reserve::text
    OR payload->'changes'->0->>'new_pitcher_id' IS DISTINCT FROM eligible::text
    OR payload->'turns'->0->>'next_order' IS DISTINCT FROM '1'
    OR payload->'events'->0->'event_data'->>'batting_order' IS DISTINCT FROM '1'
    OR payload::text LIKE '%private@example.invalid%' THEN
    RAISE EXCEPTION 'Proyección incompleta o contiene información privada: %',payload;
  END IF;
  IF (SELECT count(*) FROM public.swl_v59_fan_players('Martina'))<>1
    OR (SELECT count(*) FROM public.swl_v59_fan_players('SWL-10001'))<>1
    OR (SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>hidden))<>0
    OR (SELECT count(*) FROM public.swl_v59_fan_players(p_player_id=>batter))<>0
    OR (SELECT count(*) FROM public.swl_v59_fan_team_search('SWL-10001'))<>1
    OR (SELECT count(*) FROM public.swl_v59_fan_players(p_team_id=>home))<>1
    OR (SELECT count(*) FROM public.swl_v59_fan_players('%_'))<>0 THEN
    RAISE EXCEPTION 'Resultados de búsqueda o privacidad inesperados';
  END IF;
  RESET ROLE;
  UPDATE public.swl_live_games SET version=4,status='CANCELLED' WHERE id=g;
  SET LOCAL ROLE authenticated;
  IF (SELECT status FROM public.swl_v59_fan_game_updates WHERE game_id=g) IS DISTINCT FROM 'CANCELLED'
    OR (public.swl_v59_fan_game(g)->'game'->>'status') IS DISTINCT FROM 'CANCELLED'
    OR jsonb_array_length(public.swl_v59_fan_game(g)->'events')<>1
    OR public.swl_v59_spectator_box_source(g) IS NOT NULL
    OR jsonb_array_length(public.swl_v59_public_player_stats_page(eligible)->'games')<>0 THEN
    RAISE EXCEPTION 'Cancelación o exclusión estadística incorrecta';
  END IF;
  RESET ROLE;
  UPDATE public.swl_live_games SET version=5,status='OFFICIAL',away_runs=4 WHERE id=g;
  SET LOCAL ROLE authenticated;
  IF (SELECT status FROM public.swl_v59_fan_game_updates WHERE game_id=g) IS DISTINCT FROM 'OFFICIAL'
    OR (public.swl_v59_fan_game(g)->'game'->>'away_runs') IS DISTINCT FROM '4' THEN
    RAISE EXCEPTION 'Resultado oficial no publicado';
  END IF;
  RESET ROLE;
  IF NOT EXISTS(SELECT FROM pg_publication_tables
    WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename='swl_v59_fan_game_updates') THEN
    RAISE EXCEPTION 'Sin publicación Realtime';
  END IF;
END;
$regression$;
