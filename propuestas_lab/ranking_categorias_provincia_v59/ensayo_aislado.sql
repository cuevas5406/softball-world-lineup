\set ON_ERROR_STOP on
\ir ../ranking_provincia_normalizada_v59/fixture_aislado.sql
\ir ../ranking_provincia_normalizada_v59/instalacion.sql
\ir ../ranking_provincia_normalizada_v59/verificacion.sql
\ir instalacion.sql

INSERT INTO public.swl_game_events
SELECT id, 95, away_team_id, 'HIT',
  '{"batter_id":"00000000-0000-0000-0000-000000000001","batter_base":4,"runs":1,"rbi":1}'::jsonb
FROM public.swl_live_games WHERE id='10000000-0000-0000-0000-000000000001';

DO $acl$
DECLARE signature text;
BEGIN
  FOREACH signature IN ARRAY ARRAY['public.swl_v59_player_hits_by_province(text)', 'public.swl_v59_player_home_runs_by_province(text)', 'public.swl_v59_player_rbi_by_province(text)'] LOOP
    IF has_function_privilege('anon',signature,'EXECUTE')
       OR NOT has_function_privilege('authenticated',signature,'EXECUTE') THEN
      RAISE EXCEPTION 'PROVINCE_ACL %', signature;
    END IF;
  END LOOP;
END $acl$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $verify$
BEGIN
  IF (SELECT array_agg(place ORDER BY place) FROM public.swl_v59_player_hits_by_province(' santo domingo oeste '))
       IS DISTINCT FROM ARRAY[1,1,3]::bigint[]
     OR (SELECT count(*) FROM public.swl_v59_player_hits_by_province('Santiago') WHERE place=1 AND hits=1) <> 1
     OR (SELECT count(*) FROM public.swl_v59_player_home_runs_by_province('Santo Domingo') WHERE place=1 AND home_runs=2) <> 1
     OR (SELECT count(*) FROM public.swl_v59_player_home_runs_by_province('Santiago') WHERE place=1 AND home_runs=1) <> 1
     OR (SELECT count(*) FROM public.swl_v59_player_rbi_by_province('Santiago') WHERE place=1 AND rbi=1) <> 1
     OR EXISTS (SELECT FROM public.swl_v59_player_rbi_by_province('Santo Domingo'))
     OR EXISTS (SELECT FROM public.swl_v59_player_hits_by_province(' ')) THEN
    RAISE EXCEPTION 'PROVINCE_RANKING_CREDITS';
  END IF;
END $verify$;
RESET ROLE;

\ir reversion.sql
DO $verify$
BEGIN
  IF EXISTS (SELECT FROM unnest(ARRAY['public.swl_v59_player_hits_by_province(text)', 'public.swl_v59_player_home_runs_by_province(text)', 'public.swl_v59_player_rbi_by_province(text)']) AS f(signature)
             WHERE to_regprocedure(f.signature) IS NOT NULL)
     OR to_regprocedure('public.swl_v59_player_average_by_province(text)') IS NULL THEN
    RAISE EXCEPTION 'PROVINCE_RANKING_REVERSION';
  END IF;
END $verify$;
