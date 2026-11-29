import { PGlite } from '@electric-sql/pglite';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const db = new PGlite();
const run = (sql) => db.exec(sql);
await run(`
  CREATE ROLE anon;
  CREATE ROLE authenticated;
  CREATE SCHEMA auth;
  CREATE SCHEMA swl_private;
  CREATE TABLE auth.users(id uuid PRIMARY KEY);
  CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
    $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
  CREATE TABLE public.swl_live_games(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(), game_pin text, status text,
    created_at timestamptz DEFAULT now(), version bigint DEFAULT 0, inning int,
    is_top bool, swl_finish_reason text, swl_regulation_innings int,
    home_team_id uuid, away_team_id uuid, home_manager_id uuid, away_manager_id uuid,
    home_runs int, away_runs int, home_hits int, away_hits int,
    home_errors int, away_errors int, home_innings jsonb, away_innings jsonb,
    swl_base_players uuid[]
  );
  CREATE TABLE public.swl_game_lineups(game_id uuid,team_id uuid,pitcher_id uuid,
    defensive_positions jsonb,designated_hitter_id uuid,lineup jsonb);
  CREATE TABLE public.swl_game_events(id uuid,game_id uuid,version bigint,inning int,
    is_top bool,batting_team_id uuid,event_type text,event_data jsonb);
  CREATE TABLE public.swl_v56_pitcher_changes(game_id uuid,version bigint,team_id uuid,
    old_pitcher_id uuid,new_pitcher_id uuid);
  CREATE TABLE public.swl_v56_pitching_events(game_id uuid,version bigint,pitcher_id uuid,
    outs int,hits int,walks int,strikes_out int);
  CREATE FUNCTION public.swl_can_manage_roster(uuid) RETURNS boolean LANGUAGE sql AS
    $$ SELECT $1 = '10000000-0000-0000-0000-000000000001'::uuid
       AND auth.uid()='20000000-0000-0000-0000-000000000001'::uuid $$;
  CREATE TABLE public.players(id uuid,first_name text,last_name text,jersey_number int);
  INSERT INTO public.swl_live_games(game_pin,status) VALUES
    ('SWL-378859','OFFICIAL'),('SWL-001542','OFFICIAL'),('SWL-280507','OFFICIAL');
`);
const migration = await readFile(process.argv[2], 'utf8');
const before = (await db.query('SELECT * FROM swl_live_games ORDER BY game_pin')).rows;
const exercise = `
  DO $exercise$
  DECLARE
    game uuid := gen_random_uuid();
    manager uuid := '20000000-0000-0000-0000-000000000001';
    team uuid := '10000000-0000-0000-0000-000000000001';
    dest jsonb := '{"runner":4,"batter":2}';
    sequence jsonb := '["runner","batter"]';
  BEGIN
    INSERT INTO auth.users VALUES(manager);
    INSERT INTO public.swl_live_games(id,game_pin,status,version,inning,is_top,
      away_team_id,away_manager_id)
    VALUES(game,'SWL-990001','IN_PROGRESS',2,1,true,team,manager);
    INSERT INTO public.swl_game_events(id,game_id,version,inning,is_top,batting_team_id,event_type,event_data)
    VALUES (gen_random_uuid(),game,1,1,true,team,'HIT','{"batter_id":"runner"}'),
      (gen_random_uuid(),game,2,1,true,team,'HIT','{"batter_id":"batter"}');
    PERFORM set_config('request.jwt.claim.sub', manager::text, true);

    IF public.swl_v57_review_cl_destinations(game,2,2,0,dest,sequence,NULL) <> 1
    THEN RAISE EXCEPTION 'CL_TEST_WRONG_REVISION'; END IF;
    IF public.swl_v57_cl_box_evidence(game,2)->0->'cl_errorless'->'destinations'
       IS DISTINCT FROM dest
    THEN RAISE EXCEPTION 'CL_TEST_PRESENTATION_MISSING'; END IF;
    BEGIN
      PERFORM public.swl_v57_review_cl_destinations(game,2,2,0,dest,sequence,NULL);
      RAISE EXCEPTION 'CL_TEST_REPLAY_ACCEPTED';
    EXCEPTION WHEN serialization_failure THEN NULL;
    END;
    BEGIN
      PERFORM public.swl_v57_review_cl_destinations(game,2,2,1,'{"runner":2,"batter":2}',sequence,NULL);
      RAISE EXCEPTION 'CL_TEST_DUPLICATE_BASE_ACCEPTED';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;

    UPDATE public.swl_live_games SET version=3 WHERE id=game;
    INSERT INTO public.swl_game_events(id,game_id,version,inning,is_top,batting_team_id,event_type,event_data)
    VALUES(gen_random_uuid(),game,3,1,true,team,'UNDO_OUT','{"reverts_version":1}');
    IF public.swl_v57_cl_box_evidence(game,3)->0->'cl_errorless'->'destinations'
       IS DISTINCT FROM '{}'::jsonb
    THEN RAISE EXCEPTION 'CL_TEST_INVALIDATION_MISSING'; END IF;
    PERFORM set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    BEGIN
      PERFORM public.swl_v57_review_cl_destinations(game,3,2,1,dest,sequence,NULL);
      RAISE EXCEPTION 'CL_TEST_NON_MANAGER_ACCEPTED';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
  END;
  $exercise$;
`;
assert.match(migration, /ROLLBACK;\s*$/);
await run(migration.replace(/ROLLBACK;\s*$/, exercise + 'ROLLBACK;'));
const after = (await db.query('SELECT * FROM swl_live_games ORDER BY game_pin')).rows;
assert.deepEqual(after, before);
const { rows } = await db.query("SELECT to_regclass('swl_private.v57_cl_capture') AS evidence, to_regprocedure('public.swl_v57_cl_box_evidence(uuid,bigint)') AS rpc");
assert.deepEqual(rows,[{evidence:null,rpc:null}]);
console.log('Borrador completo en PostgreSQL aislado con esquema sintético: revisión, versión obsoleta, bases duplicadas, invalidación, autorización y rollback aprobados.');
await db.close();
