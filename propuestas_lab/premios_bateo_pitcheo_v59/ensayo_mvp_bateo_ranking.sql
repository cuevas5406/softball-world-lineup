\set ON_ERROR_STOP on
DO $guard$
BEGIN
 IF current_database() <> 'swl_award_mvp_ranking_isolated' THEN
  RAISE EXCEPTION 'SWL_MVP_SYNTHETIC_DATABASE_REQUIRED';
 END IF;
END
$guard$;
\ir ensayo_puntaje_bateo.sql
\ir fuente_bateo.sql
\ir puntaje_bateo.sql
\ir resultados_compartidos.sql
\ir publicacion_premios.sql
\ir mvp_bateo_ranking.sql

INSERT INTO public.swl_live_games
SELECT replace(g.id::text,'40000000-','50000000-')::uuid,g.status,
 ((g.created_at AT TIME ZONE 'America/Santo_Domingo')+interval '1 month') AT TIME ZONE 'America/Santo_Domingo',
 g.version,g.home_team_id,g.away_team_id,g.home_runs,g.away_runs
FROM public.swl_live_games g WHERE g.id::text LIKE '40000000-%';
INSERT INTO public.swl_game_events
SELECT replace(e.game_id::text,'40000000-','50000000-')::uuid,e.version,e.batting_team_id,e.event_type,e.event_data
FROM public.swl_game_events e WHERE e.game_id::text LIKE '40000000-%';
INSERT INTO public.swl_game_events
SELECT g.id,98,g.home_team_id,'HIT',
 '{"batter_id":"00000000-0000-0000-0000-000000000001","batter_base":1,"rbi":0,"runs":0}'::jsonb
FROM public.swl_live_games g WHERE g.id::text LIKE '50000000-%';

-- El fixture compartido también contiene partidos de enero y febrero.
UPDATE public.swl_live_games SET status='FINAL'
WHERE id::text NOT LIKE '40000000-%' AND id::text NOT LIKE '50000000-%';

DO $verify$
DECLARE
 m date := (date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo') - interval '10 months')::date;
 y date := date_trunc('year',m)::date;
 province text := 'Santo Domingo';
 town text := 'Santo Domingo Oeste';
 revision integer;
BEGIN
 IF (SELECT array_agg(place ORDER BY place) FROM swl_private.v59_award_batting_ranking_scores(m,'MONTH',province,town)
     WHERE place IS NOT NULL) IS DISTINCT FROM ARRAY[1,1,3]::bigint[]
    OR NOT EXISTS (SELECT FROM swl_private.v59_award_batting_ranking_scores(m,'MONTH',province,town)
                   WHERE place IS NULL AND score IS NULL AND stats->'rbi'='null'::jsonb AND stats->'hits'='3'::jsonb)
    OR NOT EXISTS (SELECT FROM swl_private.v59_award_batting_ranking_scores(y,'YEAR',province,town)
                   WHERE place=1 AND player_id='00000000-0000-0000-0000-000000000001'
                     AND stats->'hits'='15'::jsonb AND stats->'homeRuns'='6'::jsonb)
 THEN RAISE EXCEPTION 'SWL_MVP_RANKING_OR_COVERAGE'; END IF;
 revision := swl_private.v59_publish_batting_award('60000000-0000-0000-0000-000000000001',
   m,'MONTH',province,town,'PROVISIONAL','ranking-bateo-v2');
 IF revision IS DISTINCT FROM 1 OR NOT EXISTS (
   SELECT FROM swl_private.v59_award_revisions WHERE rules_version='ranking-bateo-v2' AND pending_count=1 AND state='PROVISIONAL'
 ) THEN RAISE EXCEPTION 'SWL_MVP_RANKING_PUBLICATION'; END IF;
END
$verify$;

\ir reversion_mvp_bateo_ranking.sql
DO $reverted$
BEGIN
 IF to_regprocedure('swl_private.v59_award_batting_ranking_scores(date,text,text,text)') IS NOT NULL
    OR NOT EXISTS (SELECT FROM swl_private.v59_award_revisions WHERE rules_version='ranking-bateo-v2')
 THEN RAISE EXCEPTION 'SWL_MVP_RANKING_REVERSION'; END IF;
END
$reverted$;
SELECT 'SWL_MVP_RANKING_ISOLATED_OK' AS result;
