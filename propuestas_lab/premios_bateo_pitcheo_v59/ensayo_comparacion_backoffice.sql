\set ON_ERROR_STOP on
\ir ../ranking_provincia_normalizada_v59/fixture_aislado.sql
\ir ../ranking_provincia_normalizada_v59/instalacion.sql

ALTER TABLE public.teams ADD COLUMN municipality text;
CREATE TABLE swl_private.v59_team_municipalities (
  province text, municipality text, PRIMARY KEY (province, municipality)
);
INSERT INTO swl_private.v59_team_municipalities VALUES
 ('Santo Domingo','Santo Domingo Oeste'), ('Santiago','Tamboril');
UPDATE public.teams SET municipality='Santo Domingo Oeste'
WHERE id='20000000-0000-0000-0000-000000000001';
UPDATE public.swl_live_games SET created_at =
  (DATE '2025-11-01' + CASE WHEN id='10000000-0000-0000-0000-000000000003'
    THEN interval '1 month' ELSE interval '0' END) AT TIME ZONE 'America/Santo_Domingo';
UPDATE public.players SET last_name='A' WHERE id='00000000-0000-0000-0000-000000000001';
UPDATE public.swl_game_events SET event_data=(event_data-'rbi') || '{"runs":1}'::jsonb
WHERE game_id='10000000-0000-0000-0000-000000000001' AND version=1;
UPDATE public.swl_live_games SET home_runs=1
WHERE id='10000000-0000-0000-0000-000000000001';

CREATE FUNCTION swl_private.pf_backoffice_require(text) RETURNS void
LANGUAGE plpgsql AS $guard$
BEGIN
 IF $1 <> 'sponsors' OR auth.uid() IS NULL
    OR current_setting('request.jwt.claim.aal',true) IS DISTINCT FROM 'aal2' THEN
   RAISE EXCEPTION 'Operador sin acceso' USING ERRCODE='42501';
 END IF;
END
$guard$;

CREATE TABLE public.swl_v56_pitching_events (
 game_id uuid, version bigint, pitcher_id uuid, outs integer, hits integer,
 walks integer, strikes_out integer
);
INSERT INTO public.swl_v56_pitching_events VALUES
 ('10000000-0000-0000-0000-000000000001',1,'00000000-0000-0000-0000-000000000001',5,2,0,3),
 ('10000000-0000-0000-0000-000000000001',2,'00000000-0000-0000-0000-000000000004',1,0,0,0),
 ('10000000-0000-0000-0000-000000000001',101,'00000000-0000-0000-0000-000000000001',99,99,99,99),
 ('10000000-0000-0000-0000-000000000002',1,'00000000-0000-0000-0000-000000000001',99,99,99,99);

\i :pitching_source
\ir fuente_bateo.sql

CREATE TEMP TABLE comparison_baseline AS
SELECT (SELECT jsonb_agg(to_jsonb(g) ORDER BY g.id) FROM public.swl_live_games g) AS games,
 (SELECT jsonb_agg(to_jsonb(e) ORDER BY to_jsonb(e)::text) FROM public.swl_game_events e) AS events,
 (SELECT jsonb_agg(to_jsonb(e) ORDER BY to_jsonb(e)::text) FROM public.swl_v56_pitching_events e) AS pitches;

\ir comparacion_backoffice.sql

BEGIN READ ONLY;
DO $grants$
DECLARE signature text := 'public.swl_v59_backoffice_award_comparison(date,text,text,text,text)';
BEGIN
 IF NOT has_function_privilege('authenticated',signature,'EXECUTE')
    OR has_function_privilege('anon',signature,'EXECUTE')
    OR has_function_privilege('service_role',signature,'EXECUTE')
 THEN RAISE EXCEPTION 'SWL_COMPARISON_GRANTS'; END IF;
END
$grants$;

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.aal = 'aal1';
DO $access$
BEGIN
 BEGIN
  PERFORM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','BATTING');
  RAISE EXCEPTION 'SWL_COMPARISON_ALLOWED_WITHOUT_MFA';
 EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM <> 'Operador sin acceso' THEN RAISE; END IF;
 END;
END
$access$;

SET LOCAL request.jwt.claim.aal = 'aal2';
DO $verify$
DECLARE batting_stats jsonb;
DECLARE pitching_stats jsonb;
BEGIN
 SELECT stats INTO STRICT batting_stats
 FROM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','BATTING',
   'Santo Domingo','Santo Domingo Oeste') WHERE name='Pelotero A';
 IF batting_stats->'hits' IS DISTINCT FROM '2'::jsonb
    OR batting_stats->'homeRuns' IS DISTINCT FROM '1'::jsonb
    OR batting_stats->'runs' IS DISTINCT FROM 'null'::jsonb
    OR batting_stats->'rbi' IS DISTINCT FROM 'null'::jsonb
    OR batting_stats ? 'place'
 THEN RAISE EXCEPTION 'SWL_COMPARISON_BATTING'; END IF;

 IF (SELECT count(*) FROM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','BATTING')) <> 3
    OR NOT EXISTS (SELECT FROM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','BATTING')
                  WHERE stats->'rbi'='0'::jsonb)
    OR NOT EXISTS (SELECT FROM public.swl_v59_backoffice_award_comparison('2025-01-01','YEAR','BATTING')
                  WHERE name='Pelotero A' AND stats->'hits'='4'::jsonb)
    OR EXISTS (SELECT FROM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','BATTING','Santiago','Tamboril'))
 THEN RAISE EXCEPTION 'SWL_COMPARISON_PERIOD_OR_TERRITORY'; END IF;

 SELECT stats INTO STRICT pitching_stats
 FROM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','PITCHING');
 IF pitching_stats IS DISTINCT FROM '{"games":1,"outs":5,"hitsAllowed":2,"walks":0,"strikeouts":3}'::jsonb
    OR EXISTS (SELECT FROM public.swl_v59_backoffice_award_comparison('2025-12-01','MONTH','PITCHING'))
 THEN RAISE EXCEPTION 'SWL_COMPARISON_PITCHING'; END IF;

 BEGIN
  PERFORM public.swl_v59_backoffice_award_comparison('2025-11-01','MONTH','PITCHING',
    'Santiago','Santo Domingo Oeste');
  RAISE EXCEPTION 'SWL_COMPARISON_CROSSED_TERRITORY';
 EXCEPTION WHEN invalid_parameter_value THEN
  IF SQLERRM <> 'SWL_AWARD_COMPARISON_INVALID_LOCATION' THEN RAISE; END IF;
 END;
END
$verify$;
ROLLBACK;

\ir reversion_comparacion_backoffice.sql
DO $reverted$
BEGIN
 IF to_regprocedure('public.swl_v59_backoffice_award_comparison(date,text,text,text,text)') IS NOT NULL
    OR to_regprocedure('swl_private.game_pitching(uuid,uuid)') IS NULL
    OR EXISTS (
      SELECT FROM comparison_baseline b
      WHERE b.games IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(g) ORDER BY g.id) FROM public.swl_live_games g)
       OR b.events IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(e) ORDER BY to_jsonb(e)::text) FROM public.swl_game_events e)
       OR b.pitches IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(e) ORDER BY to_jsonb(e)::text) FROM public.swl_v56_pitching_events e)
    )
 THEN RAISE EXCEPTION 'SWL_COMPARISON_REVERSION'; END IF;
END
$reverted$;
SELECT 'SWL_AWARD_COMPARISON_ISOLATED_OK' AS result;
