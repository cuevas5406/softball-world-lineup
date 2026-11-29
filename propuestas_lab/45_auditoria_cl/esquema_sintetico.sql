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
CREATE TABLE public.swl_game_batting_turns(game_id uuid, team_id uuid);
CREATE TABLE swl_private.v57_dp_undo_state(game_id uuid, version bigint, prior jsonb);
INSERT INTO swl_private.v57_dp_undo_state
SELECT id, v, jsonb_build_object('schema_version', v, 'outs', v - 1)
FROM public.swl_live_games CROSS JOIN generate_series(1,2) AS v
WHERE game_pin IN ('SWL-378859','SWL-280507');
