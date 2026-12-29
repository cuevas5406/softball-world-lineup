\set ON_ERROR_STOP on
DO $$ BEGIN
 IF current_database()<>'swl_final_ranking_isolated' OR current_setting('server_version_num')<>'170011'
 THEN RAISE EXCEPTION 'Solo base sintética PostgreSQL 17.11'; END IF;
END $$;
\ir ../premios_bateo_pitcheo_v59/ensayo_puntaje_bateo.sql
\ir ../premios_bateo_pitcheo_v59/fuente_bateo.sql

-- Interfaces sintéticas para dependencias de gestión y lectura del Box Score.
CREATE FUNCTION public.swl_can_manage_roster(uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT auth.uid()='70000000-0000-0000-0000-000000000001' AND $1='20000000-0000-0000-0000-000000000001'
$$;
ALTER TABLE public.swl_live_games ADD COLUMN swl_cl_capture_enabled boolean NOT NULL DEFAULT false;
CREATE TABLE public.swl_v56_pitching_events(game_id uuid,pitcher_id uuid,version bigint);
CREATE TABLE public.swl_game_lineups(game_id uuid,pitcher_id uuid);
CREATE TABLE public.swl_v56_pitcher_changes(game_id uuid,old_pitcher_id uuid,new_pitcher_id uuid,version bigint);
CREATE FUNCTION public.swl_v57_cl_box_evidence(uuid,bigint) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT '[]'::jsonb $$;
CREATE FUNCTION public.swl_v59_spectator_box_source(uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('game',to_jsonb(g),'events','[]'::jsonb,'pitches','[]'::jsonb,
 'changes','[]'::jsonb,'lineups','[]'::jsonb,'players',jsonb_build_array(jsonb_build_object('document','SYNTHETIC')))
 FROM public.swl_live_games g WHERE id=$1
$$;
\ir sectores.sql
\ir bateo.sql
\ir pitcheo.sql
SELECT set_config('request.jwt.claim.sub','70000000-0000-0000-0000-000000000001',false);
DO $verify$
DECLARE
 m date := (date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo')-interval '10 months')::date;
 team uuid := '20000000-0000-0000-0000-000000000001';
 town text := 'Santo Domingo Oeste';
 p jsonb; page jsonb; next_page jsonb; written text;
BEGIN
 written:=public.swl_v59_set_team_ranking_sector(team,NULL,'  Sector A  ');
 IF written IS DISTINCT FROM 'Sector A'
 OR public.swl_v59_team_ranking_sector(team) IS DISTINCT FROM 'Sector A' THEN
  RAISE EXCEPTION 'Sector no guardado'; END IF;
 IF NOT EXISTS(SELECT FROM public.swl_v59_ranking_sectors('Santo Domingo',town) WHERE sector_key='sector a') THEN
  RAISE EXCEPTION 'Sector no catalogado'; END IF;
 p:=public.swl_v59_live_batting_top(m,'MONTH','Santo Domingo',town,5,'sector a');
 IF p->>'state'<>'LIVE' OR jsonb_array_length(p->'positions')<>3
 OR (SELECT array_agg((r->>'place')::int ORDER BY (r->>'place')::int) FROM jsonb_array_elements(p->'positions') r)
 IS DISTINCT FROM ARRAY[1,1,3] THEN RAISE EXCEPTION 'Ranking bateo inesperado: %',p; END IF;
 IF p IS DISTINCT FROM public.swl_v59_live_batting_top(m,'MONTH','Santo Domingo',town,5,NULL)
 THEN RAISE EXCEPTION 'Sector y municipio difieren con un único equipo'; END IF;
 BEGIN
  PERFORM public.swl_v59_set_team_ranking_sector(team,NULL,'Otro');
  RAISE EXCEPTION 'Actualización obsoleta admitida';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
 BEGIN
  PERFORM public.swl_v59_live_batting_top(m,'MONTH','Santo Domingo',town,5,'inexistente');
  RAISE EXCEPTION 'Sector inexistente admitido';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 INSERT INTO public.swl_live_games(id,status,created_at,version,home_team_id,away_team_id,home_runs,away_runs)
 SELECT ('80000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid,'OFFICIAL',
 m::timestamp AT TIME ZONE 'America/Santo_Domingo',1,team,'20000000-0000-0000-0000-000000000002',0,0
 FROM generate_series(1,4) n;
 INSERT INTO public.swl_game_lineups SELECT id,'00000000-0000-0000-0000-000000000001' FROM public.swl_live_games;
 INSERT INTO public.swl_game_lineups SELECT id,'00000000-0000-0000-0000-000000000004' FROM public.swl_live_games;
 page:=public.swl_v59_live_pitching_page(m,'MONTH','Santo Domingo',town,NULL,NULL,NULL,'sector a');
 IF jsonb_array_length(page->'games')<>5 OR page->'next'='null'::jsonb
 OR jsonb_array_length(page->'players')<>1
 OR EXISTS(SELECT FROM jsonb_array_elements(page->'games') r WHERE r->'source'?'players' OR r->'scope'<>jsonb_build_array(team))
 THEN RAISE EXCEPTION 'Página de pitcheo inválida: %',page; END IF;
 next_page:=public.swl_v59_live_pitching_page(m,'MONTH','Santo Domingo',town,
 (page->'next'->>'date')::timestamptz,(page->'next'->>'id')::uuid,page->>'snapshot','sector a');
 IF jsonb_array_length(next_page->'games')<>2 OR next_page->'next'<>'null'::jsonb THEN
  RAISE EXCEPTION 'Paginación inválida'; END IF;
 UPDATE public.swl_live_games SET version=version+1 WHERE id='80000000-0000-0000-0000-000000000001';
 BEGIN
  PERFORM public.swl_v59_live_pitching_page(m,'MONTH','Santo Domingo',town,
  (page->'next'->>'date')::timestamptz,(page->'next'->>'id')::uuid,page->>'snapshot','sector a');
  RAISE EXCEPTION 'Cursor obsoleto admitido';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
 IF has_function_privilege('anon','public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)','EXECUTE')
 OR has_function_privilege('authenticated','swl_private.v59_live_batting_scores_by_sector(date,text,text,text,text)','EXECUTE')
 OR has_table_privilege('authenticated','swl_private.v59_ranking_team_sectors','SELECT')
 THEN RAISE EXCEPTION 'Privilegios excesivos'; END IF;
 PERFORM set_config('request.jwt.claim.sub','70000000-0000-0000-0000-000000000002',false);
 BEGIN
  PERFORM public.swl_v59_set_team_ranking_sector(team,'Sector A','Otro');
  RAISE EXCEPTION 'Mánager ajeno admitido';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub','',false);
 BEGIN
  PERFORM public.swl_v59_live_batting_top(m,'MONTH',NULL,NULL,5,NULL);
  RAISE EXCEPTION 'Consulta anónima admitida';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $verify$;
\ir reversion_pitcheo.sql
\ir reversion.sql
\ir reversion_sectores.sql
DO $$ BEGIN
 IF to_regclass('swl_private.v59_ranking_team_sectors') IS NOT NULL
 OR to_regprocedure('public.swl_v59_live_batting_top(date,text,text,text,integer,text)') IS NOT NULL
 OR to_regprocedure('public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)') IS NOT NULL
 THEN RAISE EXCEPTION 'Reversión incompleta'; END IF;
END $$;
SELECT 'SWL_RANKING_DINAMICO_ISOLATED_OK' AS result;
