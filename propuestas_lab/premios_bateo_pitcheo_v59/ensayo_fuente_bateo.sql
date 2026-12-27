\set ON_ERROR_STOP on
\ir ../ranking_provincia_normalizada_v59/fixture_aislado.sql
\ir ../ranking_provincia_normalizada_v59/instalacion.sql

ALTER TABLE public.teams ADD COLUMN municipality text;
CREATE TABLE swl_private.v59_team_municipalities (
  province text, municipality text, PRIMARY KEY (province, municipality)
);
INSERT INTO swl_private.v59_team_municipalities VALUES
 ('Santo Domingo', 'Santo Domingo Oeste'), ('Santo Domingo', 'Los Alcarrizos'),
 ('Santiago', 'Tamboril');

UPDATE public.teams SET municipality='Santo Domingo Oeste'
WHERE id='20000000-0000-0000-0000-000000000001';
-- El segundo equipo de Santo Domingo conserva su provincia y no tiene municipio.
UPDATE public.swl_live_games
SET created_at = (
    date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo')
    - interval '1 year'
    + CASE WHEN id='10000000-0000-0000-0000-000000000003' THEN interval '1 month'
           ELSE interval '0' END
  ) AT TIME ZONE 'America/Santo_Domingo';
UPDATE public.swl_game_events SET event_data=(event_data - 'rbi') || '{"runs":1}'::jsonb
WHERE game_id='10000000-0000-0000-0000-000000000001' AND version=1;

\ir fuente_bateo.sql
DO $verify$
DECLARE
  starts date := (date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') -
                  interval '1 year')::date;
  signature text := 'swl_private.v59_award_batting_credits(date,text,text,text)';
BEGIN
  IF (SELECT count(*) FROM swl_private.v59_award_batting_credits(starts,'MONTH')) <> 3
     OR (SELECT count(*) FROM swl_private.v59_award_batting_credits(starts,'YEAR','Santo Domingo')) <> 6
     OR (SELECT count(*) FROM swl_private.v59_award_batting_credits(starts,'YEAR','Santo Domingo','Santo Domingo Oeste')) <> 3
     OR EXISTS (SELECT FROM swl_private.v59_award_batting_credits(starts,'YEAR','Santiago'))
     OR NOT EXISTS (SELECT FROM swl_private.v59_award_batting_credits(starts,'MONTH') WHERE rbi IS NULL)
     OR has_function_privilege('anon', signature, 'EXECUTE')
     OR has_function_privilege('authenticated', signature, 'EXECUTE')
     OR has_function_privilege('service_role', signature, 'EXECUTE')
  THEN RAISE EXCEPTION 'SWL_AWARD_BATTING_SCOPE_OR_COVERAGE'; END IF;
  BEGIN
    PERFORM swl_private.v59_award_batting_credits(starts,'YEAR','Santiago','Los Alcarrizos');
    RAISE EXCEPTION 'Municipio de otra provincia admitido';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF SQLERRM <> 'SWL_AWARD_INVALID_LOCATION' THEN RAISE; END IF;
  END;
END $verify$;

\ir reversion_fuente_bateo.sql
DO $verify$
BEGIN
  IF to_regprocedure('swl_private.v59_award_batting_credits(date,text,text,text)') IS NOT NULL
     OR to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
  THEN RAISE EXCEPTION 'SWL_AWARD_BATTING_REVERSION'; END IF;
END $verify$;
