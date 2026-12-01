-- Solo en PostgreSQL desechable con SWL-Fixtures-aislados.sql cargado.
-- Ejecutar DESPUÉS de crear las funciones, ANTES del ROLLBACK.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000099',true);
DO $tests$
DECLARE
  gid uuid := '00000000-0000-0000-0000-000000000021';
  pid uuid := '00000000-0000-0000-0000-000000000001';
  result jsonb;
  rejected boolean;
  first_page jsonb;
  second_page jsonb;
  cursor jsonb;
BEGIN
  IF (SELECT count(*) FROM public.swl_v58_confirmed_schedule()) <> 1 THEN
    RAISE EXCEPTION 'AGENDA: accepted unlinked expected 1';
  END IF;
  IF EXISTS (SELECT FROM public.swl_v58_confirmed_schedule()
             WHERE game_id IS NOT NULL OR away_team_id IS NULL) THEN
    RAISE EXCEPTION 'AGENDA: canceled or incomplete challenge leaked';
  END IF;
  result := public.swl_v58_runner_card(gid,7,1);
  IF result->>'player_id' IS DISTINCT FROM pid::text
     OR (result->>'game_version')::bigint <> 7 THEN
    RAISE EXCEPTION 'RUNNER: identity mismatch';
  END IF;
  -- El corredor de la base no debe confundirse con el de otra base.
  IF (result->>'team_id') IS DISTINCT FROM '00000000-0000-0000-0000-000000000012' THEN
    RAISE EXCEPTION 'RUNNER: batting team mismatch';
  END IF;
  IF public.swl_v58_runner_card(gid,6,1) IS NOT NULL THEN
    RAISE EXCEPTION 'RUNNER: stale version accepted';
  END IF;
  IF public.swl_v58_runner_card(gid,7,2) IS NOT NULL
     OR public.swl_v58_runner_card(gid,7,0) IS NOT NULL THEN
    RAISE EXCEPTION 'RUNNER: empty or invalid base accepted';
  END IF;
  IF public.swl_v58_runner_card('00000000-0000-0000-0000-000000000022',1,1) IS NOT NULL THEN
    RAISE EXCEPTION 'RUNNER: canceled game accepted';
  END IF;
  rejected := false;
  BEGIN
    PERFORM public.swl_v58_public_player_stats_page(pid,NULL,'00000000-0000-0000-0000-000000000021');
  EXCEPTION WHEN invalid_parameter_value THEN
    rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'STATS: half cursor accepted'; END IF;
  rejected := false;
  BEGIN
    PERFORM public.swl_v58_public_player_stats_page(pid,NULL,NULL,now(),now()-interval '1 day');
  EXCEPTION WHEN invalid_parameter_value THEN
    rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'STATS: reversed dates accepted'; END IF;
  first_page := public.swl_v58_public_player_stats_page(pid);
  IF jsonb_array_length(first_page->'games') <> 5 OR first_page->'next' IS NULL THEN
    RAISE EXCEPTION 'STATS: first page must have 5 games and cursor';
  END IF;
  cursor := first_page->'next';
  second_page := public.swl_v58_public_player_stats_page(
    pid,(cursor->>'date')::timestamptz,(cursor->>'id')::uuid);
  IF jsonb_array_length(second_page->'games') <> 2 OR second_page->'next' IS DISTINCT FROM 'null'::jsonb THEN
    RAISE EXCEPTION 'STATS: second page expected 2 games no cursor; got games=%, next=%, cursor=%', jsonb_array_length(second_page->'games'), second_page->'next', cursor;
  END IF;
  IF (first_page->'games'->0->'game'->>'id') IS DISTINCT FROM
       '00000000-0000-0000-0000-000000000107' THEN
    RAISE EXCEPTION 'STATS: wrong newest game';
  END IF;
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
      pid,NULL,NULL,'2026-01-05 00:00+00','2026-01-07 00:00+00')->'games') <> 2 THEN
    RAISE EXCEPTION 'STATS: date interval filtering failed';
  END IF;
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
      pid,NULL,NULL,NULL,NULL,'00000000-0000-0000-0000-000000000099')->'games') <> 0 THEN
    RAISE EXCEPTION 'STATS: unrelated team must have no games';
  END IF;
  -- Aislamiento: cambiar identidad del corredor sin tocar el partido debe invalidar la ficha.
  UPDATE public.swl_v56_runner_identity SET game_version=6 WHERE game_id=gid;
  IF public.swl_v58_runner_card(gid,7,1) IS NOT NULL THEN
    RAISE EXCEPTION 'RUNNER: outdated runner identity accepted';
  END IF;
  UPDATE public.swl_v56_runner_identity SET game_version=7 WHERE game_id=gid;

  -- Un jugador existente sin participaciones oficiales no debe heredar estadísticas.
  INSERT INTO public.players(id,universal_id,first_name,last_name,jersey_number)
  VALUES ('00000000-0000-0000-0000-000000000002','SWL-TEST2','Otro','Pelotero','8');
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
    '00000000-0000-0000-0000-000000000002')->'games') <> 0 THEN
    RAISE EXCEPTION 'STATS: another player inherited games';
  END IF;
  rejected := false;
  BEGIN
    PERFORM public.swl_v58_public_player_stats_page(
      '00000000-0000-0000-0000-000000000099');
  EXCEPTION WHEN invalid_parameter_value THEN rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'STATS: missing player accepted'; END IF;

  -- El jugador fue alineado por Visitante, no por Local: nunca atribuirlo
  -- al rival por el simple hecho de que ambos participaron en el partido.
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
    pid,NULL,NULL,NULL,NULL,'00000000-0000-0000-0000-000000000012')->'games') <> 5 THEN
    RAISE EXCEPTION 'STATS: represented team missing player games';
  END IF;
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
    pid,NULL,NULL,NULL,NULL,'00000000-0000-0000-0000-000000000011')->'games') <> 0 THEN
    RAISE EXCEPTION 'STATS: rival team incorrectly credited player';
  END IF;
  -- Sustituto que no figuraba en la alineación inicial: su entrada se
  -- atribuye al equipo de la sustitución, nunca al adversario.
  INSERT INTO public.players(id,universal_id,first_name,last_name,jersey_number)
  VALUES ('00000000-0000-0000-0000-000000000003','SWL-TEST3','Refuerzo','Prueba','33');
  INSERT INTO public.swl_game_events(game_id,batting_team_id,version,event_data)
  VALUES ('00000000-0000-0000-0000-000000000107',
          '00000000-0000-0000-0000-000000000012',9,
          '{"incoming_player_id":"00000000-0000-0000-0000-000000000003"}'::jsonb);
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
    '00000000-0000-0000-0000-000000000003',NULL,NULL,NULL,NULL,
    '00000000-0000-0000-0000-000000000012')->'games') <> 1 THEN
    RAISE EXCEPTION 'STATS: substitute not credited to represented team';
  END IF;
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
    '00000000-0000-0000-0000-000000000003',NULL,NULL,NULL,NULL,
    '00000000-0000-0000-0000-000000000011')->'games') <> 0 THEN
    RAISE EXCEPTION 'STATS: substitute credited to opposing team';
  END IF;
  -- Lanzador sustituto: comprobar equipo defensivo a través de pitcher_changes.
  INSERT INTO public.swl_v56_pitcher_changes(game_id,team_id,old_pitcher_id,new_pitcher_id,version)
  VALUES ('00000000-0000-0000-0000-000000000106',
          '00000000-0000-0000-0000-000000000011',NULL,
          '00000000-0000-0000-0000-000000000003',8);
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(
    '00000000-0000-0000-0000-000000000003',NULL,NULL,NULL,NULL,
    '00000000-0000-0000-0000-000000000011')->'games') <> 1 THEN
    RAISE EXCEPTION 'STATS: replacement pitcher not credited to defense team';
  END IF;
  -- Una segunda cuenta autenticada ve el mismo historial deportivo público,
  -- pero una sesión anónima no recibe información.
  PERFORM set_config('request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000000098',true);
  IF jsonb_array_length(public.swl_v58_public_player_stats_page(pid)->'games') <> 5 THEN
    RAISE EXCEPTION 'STATS: authenticated spectator cannot read public sports data';
  END IF;
  IF (SELECT count(*) FROM public.swl_v58_confirmed_schedule()) <> 1 THEN
    RAISE EXCEPTION 'AGENDA: authenticated spectator cannot see confirmed challenges';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','',true);
  IF public.swl_v58_runner_card(gid,7,1) IS NOT NULL THEN
    RAISE EXCEPTION 'RUNNER: anonymous session received runner identity';
  END IF;
  PERFORM set_config('request.jwt.claim.sub',
    '00000000-0000-0000-0000-000000000099',true);
  RAISE NOTICE 'Synthetic functional checks passed';
END;
$tests$;

-- Prueba de permisos reales por rol PostgreSQL, no solo simulación de auth.uid().
DO $roles$
DECLARE
  denied boolean := false;
BEGIN
  EXECUTE 'SET LOCAL ROLE anon';
  BEGIN
    PERFORM public.swl_v58_confirmed_schedule();
  EXCEPTION WHEN insufficient_privilege THEN denied := true;
  END;
  IF NOT denied THEN
    EXECUTE 'RESET ROLE';
    RAISE EXCEPTION 'ROLE: anon executed confirmed schedule';
  END IF;
  denied := false;
  BEGIN
    PERFORM public.swl_v58_runner_card(
      '00000000-0000-0000-0000-000000000021',7,1);
  EXCEPTION WHEN insufficient_privilege THEN denied := true;
  END;
  IF NOT denied THEN
    EXECUTE 'RESET ROLE';
    RAISE EXCEPTION 'ROLE: anon executed runner card';
  END IF;
  denied := false;
  BEGIN
    PERFORM public.swl_v58_public_player_stats_page(
      '00000000-0000-0000-0000-000000000001');
  EXCEPTION WHEN insufficient_privilege THEN denied := true;
  END;
  EXECUTE 'RESET ROLE';
  IF NOT denied THEN RAISE EXCEPTION 'ROLE: anon executed player stats'; END IF;
END;
$roles$;
