\set ON_ERROR_STOP on
\ir ../ranking_provincia_normalizada_v59/fixture_aislado.sql
\ir ../ranking_provincia_normalizada_v59/instalacion.sql

ALTER TABLE public.teams ADD COLUMN municipality text;
CREATE TABLE swl_private.v59_team_municipalities (
  province text, municipality text, PRIMARY KEY (province, municipality)
);
ALTER TABLE public.swl_live_games ADD COLUMN swl_cl_capture_enabled boolean;
CREATE TABLE public.swl_game_lineups(game_id uuid, pitcher_id uuid);
CREATE TABLE public.swl_v56_pitcher_changes(
  game_id uuid, version bigint, old_pitcher_id uuid, new_pitcher_id uuid
);
CREATE TABLE public.swl_v56_pitching_events(game_id uuid, version bigint, pitcher_id uuid);

CREATE FUNCTION swl_private.pf_backoffice_require(text) RETURNS void
LANGUAGE plpgsql AS $guard$
BEGIN
  IF $1 <> 'sponsors' OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Operador sin acceso' USING ERRCODE = '42501';
  END IF;
END
$guard$;

CREATE FUNCTION public.swl_v59_spectator_box_source(uuid) RETURNS jsonb
LANGUAGE sql STABLE AS $source$
  SELECT jsonb_build_object('game',to_jsonb(g),'lineups','[]'::jsonb,'changes','[]'::jsonb,
    'events','[]'::jsonb,'pitches','[]'::jsonb,'players','[{"first_name":"Privado"}]'::jsonb)
  FROM public.swl_live_games g WHERE g.id=$1 AND auth.uid() IS NOT NULL
$source$;

CREATE FUNCTION public.swl_v57_cl_box_evidence(uuid,bigint) RETURNS jsonb
LANGUAGE sql STABLE AS $source$
  SELECT jsonb_build_array(jsonb_build_object('version',$2,'facts','{}'::jsonb))
$source$;

\i :awards_install
DO $verify$
DECLARE
  reader text := 'public.swl_v59_award_standings(date,text,text,text,text)';
  publisher text := 'swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb)';
BEGIN
  IF to_regprocedure('swl_private.v59_award_batting_credits(date,text,text,text)') IS NULL
     OR to_regprocedure('swl_private.v59_award_batting_scores(date,text,text,text)') IS NULL
     OR to_regprocedure('swl_private.v59_award_pitching_page(date,text,timestamptz,uuid)') IS NULL
     OR to_regprocedure(reader) IS NULL OR to_regprocedure(publisher) IS NULL
     OR EXISTS (SELECT FROM swl_private.v59_award_revisions)
     OR EXISTS (SELECT FROM swl_private.v59_award_publication_rules)
     OR NOT has_function_privilege('authenticated',reader,'EXECUTE')
     OR has_function_privilege('authenticated',publisher,'EXECUTE')
     OR has_function_privilege('anon',reader,'EXECUTE')
  THEN RAISE EXCEPTION 'SWL_AWARD_PACKAGE_INSTALL'; END IF;
END
$verify$;

\i :awards_revert
DO $verify$
BEGIN
  IF to_regprocedure('public.swl_v59_award_standings(date,text,text,text,text)') IS NOT NULL
     OR to_regclass('swl_private.v59_award_revisions') IS NOT NULL
     OR to_regclass('swl_private.v59_award_publication_rules') IS NOT NULL
     OR to_regprocedure('swl_private.v59_award_batting_scores(date,text,text,text)') IS NOT NULL
     OR to_regprocedure('swl_private.v59_award_pitching_page(date,text,timestamptz,uuid)') IS NOT NULL
     OR to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
     OR to_regprocedure('public.swl_v59_spectator_box_source(uuid)') IS NULL
  THEN RAISE EXCEPTION 'SWL_AWARD_PACKAGE_REVERSION'; END IF;
END
$verify$;
