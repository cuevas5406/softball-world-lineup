\set ON_ERROR_STOP on
DO $isolated$
BEGIN
  IF current_database() <> 'swl_award_closure_isolated' THEN
    RAISE EXCEPTION 'SWL_MVP_SYNTHETIC_DATABASE_REQUIRED';
  END IF;
END
$isolated$;

-- Este archivo modifica únicamente los tres partidos sintéticos creados por el fixture.
\ir ensayo_puntaje_bateo.sql
\ir fuente_bateo.sql
\ir puntaje_bateo.sql
\ir resultados_compartidos.sql
\ir publicacion_premios.sql

INSERT INTO swl_private.v59_award_publication_rules
VALUES ('BATTING','sintetica-cierre-1',true);

-- El marcador sintético tiene una tercera carrera que aún no se atribuyó.
UPDATE public.swl_live_games SET home_runs=3
WHERE id IN ('40000000-0000-0000-0000-000000000001',
             '40000000-0000-0000-0000-000000000002',
             '40000000-0000-0000-0000-000000000003');

DO $before$
DECLARE
  starts date := (date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo') -
                  interval '10 months')::date;
  generated integer;
BEGIN
  generated := swl_private.v59_publish_batting_award(
    '90000000-0000-0000-0000-000000000011',starts,'MONTH',
    'Santo Domingo','Santo Domingo Oeste','PROVISIONAL','sintetica-cierre-1');
  IF generated IS DISTINCT FROM 1 OR NOT EXISTS (
    SELECT FROM swl_private.v59_award_revisions WHERE revision=1
      AND state='PROVISIONAL' AND pending_count=4
  ) OR EXISTS (SELECT FROM swl_private.v59_award_positions)
  THEN RAISE EXCEPTION 'SWL_MVP_PROVISIONAL_INCOMPLETE'; END IF;

  BEGIN
    PERFORM swl_private.v59_publish_batting_award(
      '90000000-0000-0000-0000-000000000012',starts,'MONTH',
      'Santo Domingo','Santo Domingo Oeste','OFFICIAL','sintetica-cierre-1');
    RAISE EXCEPTION 'Se permitió cerrar con créditos incompletos';
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    IF SQLERRM <> 'SWL_AWARD_PERIOD_OR_COVERAGE_PENDING' THEN RAISE; END IF;
  END;
END
$before$;

-- La jugada conocida del fixture fue un jonrón solitario. Se completa su
-- evidencia sintética para probar la conciliación con el marcador oficial.
UPDATE public.swl_game_events
SET event_data=event_data || jsonb_build_object(
  'batter_base',4,'runs',1,'rbi',1,
  'scoring_player_ids',jsonb_build_array('00000000-0000-0000-0000-000000000003'::text)
)
WHERE game_id IN ('40000000-0000-0000-0000-000000000001',
                  '40000000-0000-0000-0000-000000000002',
                  '40000000-0000-0000-0000-000000000003')
  AND version=31;

DO $after$
DECLARE
  starts date := (date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo') -
                  interval '10 months')::date;
  published integer;
  same_revision integer;
  result jsonb;
BEGIN
  published := swl_private.v59_publish_batting_award(
    '90000000-0000-0000-0000-000000000012',starts,'MONTH',
    'Santo Domingo','Santo Domingo Oeste','OFFICIAL','sintetica-cierre-1');
  same_revision := swl_private.v59_publish_batting_award(
    '90000000-0000-0000-0000-000000000012',starts,'MONTH',
    'Santo Domingo','Santo Domingo Oeste','OFFICIAL','sintetica-cierre-1');
  PERFORM set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
  result := public.swl_v59_award_standings(
    starts,'MONTH','BATTING','Santo Domingo','Santo Domingo Oeste');
  IF published IS DISTINCT FROM 2 OR same_revision IS DISTINCT FROM 2
     OR result->>'state' IS DISTINCT FROM 'OFFICIAL'
     OR result->>'revision' IS DISTINCT FROM '2'
     OR (SELECT jsonb_agg(p.entry->'place' ORDER BY p.seq)
         FROM jsonb_array_elements(result->'positions') WITH ORDINALITY AS p(entry,seq))
        IS DISTINCT FROM '[1,1,3,4]'::jsonb
     OR result->'positions'->2->'stats'->>'homeRuns' IS DISTINCT FROM '3'
     OR result->'positions'->2->'stats'->>'rbi' IS DISTINCT FROM '3'
     OR result->'positions'->2->'stats'->>'runs' IS DISTINCT FROM '3'
     OR (SELECT count(*) FROM swl_private.v59_award_revisions) <> 2
  THEN RAISE EXCEPTION 'SWL_MVP_OFFICIAL_AFTER_COVERAGE'; END IF;
END
$after$;

\ir reversion_publicacion_premios.sql
\ir reversion_resultados_compartidos.sql
\ir reversion_puntaje_bateo.sql
\ir reversion_fuente_bateo.sql
