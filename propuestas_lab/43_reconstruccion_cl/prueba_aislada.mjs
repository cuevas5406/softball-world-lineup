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
  CREATE TABLE public.players(id uuid,first_name text,last_name text,jersey_number int);
  INSERT INTO public.swl_live_games(game_pin,status) VALUES
    ('SWL-378859','OFFICIAL'),('SWL-001542','OFFICIAL'),('SWL-280507','OFFICIAL');
`);
const migration = await readFile(process.argv[2], 'utf8');
const before = (await db.query('SELECT * FROM swl_live_games ORDER BY game_pin')).rows;
await run(migration);
const after = (await db.query('SELECT * FROM swl_live_games ORDER BY game_pin')).rows;
assert.deepEqual(after, before);
const { rows } = await db.query("SELECT to_regclass('swl_private.v57_cl_capture') AS evidence, to_regprocedure('public.swl_v57_cl_box_evidence(uuid,bigint)') AS rpc");
assert.deepEqual(rows,[{evidence:null,rpc:null}]);
console.log('Borrador completo en PostgreSQL aislado con esquema sintético: validaciones internas y rollback total aprobados.');
await db.close();
