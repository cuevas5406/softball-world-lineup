\set ON_ERROR_STOP on
\ir ensayo_fuente_bateo.sql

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

INSERT INTO public.swl_live_games
SELECT ('80000000-0000-0000-0000-00000000000' || n)::uuid,
       CASE WHEN n=8 THEN 'FINAL' ELSE 'OFFICIAL' END,
       ((date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo') - interval '10 months')
        AT TIME ZONE 'America/Santo_Domingo'), 30,
       '20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002',0,0,true
FROM generate_series(1,8) n;
INSERT INTO public.swl_v56_pitching_events VALUES
 ('80000000-0000-0000-0000-000000000007',30,'00000000-0000-0000-0000-000000000001'),
 ('80000000-0000-0000-0000-000000000007',30,'00000000-0000-0000-0000-000000000004'),
 ('80000000-0000-0000-0000-000000000007',31,'00000000-0000-0000-0000-000000000002');

\ir fuente_pitcheo.sql
DO $verify$
DECLARE
  starts date := (date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') -
                  interval '10 months')::date;
  signature text := 'swl_private.v59_award_pitching_page(date,text,timestamptz,uuid)';
  first_page jsonb;
  next_page jsonb;
BEGIN
  BEGIN
    PERFORM swl_private.v59_award_pitching_page(starts,'MONTH');
    RAISE EXCEPTION 'SWL_AWARD_PITCHING_OPERATOR_REQUIRED';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
  first_page := swl_private.v59_award_pitching_page(starts,'MONTH');
  next_page := swl_private.v59_award_pitching_page(starts,'MONTH',
    (first_page->'next'->>'date')::timestamptz,(first_page->'next'->>'id')::uuid);
  IF jsonb_array_length(first_page->'games') IS DISTINCT FROM 5
     OR jsonb_array_length(next_page->'games') IS DISTINCT FROM 2
     OR next_page->'next' IS DISTINCT FROM 'null'::jsonb
     OR first_page->'certifiedPlayerIds' IS DISTINCT FROM '["00000000-0000-0000-0000-000000000001"]'::jsonb
     OR first_page->'games'->0->'evidence'->0->>'version' IS DISTINCT FROM '30'
     OR first_page->'games'->0 ? 'players'
     OR EXISTS (
       SELECT FROM jsonb_array_elements(first_page->'games') a
       JOIN jsonb_array_elements(next_page->'games') b ON a->'game'->>'id'=b->'game'->>'id'
     )
     OR has_function_privilege('anon',signature,'EXECUTE')
     OR has_function_privilege('authenticated',signature,'EXECUTE')
     OR has_function_privilege('service_role',signature,'EXECUTE')
  THEN RAISE EXCEPTION 'SWL_AWARD_PITCHING_PAGE_CONTENT'; END IF;
END
$verify$;

\ir reversion_fuente_pitcheo.sql
DO $verify$
BEGIN
  IF to_regprocedure('swl_private.v59_award_pitching_page(date,text,timestamptz,uuid)') IS NOT NULL
     OR to_regprocedure('public.swl_v59_spectator_box_source(uuid)') IS NULL
  THEN RAISE EXCEPTION 'SWL_AWARD_PITCHING_PAGE_REVERSION'; END IF;
END
$verify$;
