-- SOLO base PostgreSQL desechable y vacía. Nunca ejecutar en LAB.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
CREATE TABLE public.players(id uuid PRIMARY KEY, universal_id text, first_name text, last_name text, jersey_number text);
CREATE TABLE public.teams(id uuid PRIMARY KEY,name text);
CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,created_at timestamptz,home_team_id uuid,away_team_id uuid,version bigint,status text,is_top boolean,swl_cl_capture_enabled boolean);
CREATE TABLE public.swl_v56_challenges(id uuid PRIMARY KEY,game_id uuid,home_team_id uuid,away_team_id uuid,scheduled_at timestamptz,stadium text,status text);
CREATE TABLE public.swl_v56_runner_identity(game_id uuid PRIMARY KEY,game_version bigint,first_player_id uuid,second_player_id uuid,third_player_id uuid);
CREATE TABLE public.swl_game_lineups(game_id uuid,team_id uuid,pitcher_id uuid,defensive_positions jsonb,lineup jsonb);
CREATE TABLE public.swl_v56_pitching_events(game_id uuid,pitcher_id uuid,version bigint);
CREATE TABLE public.swl_v56_pitcher_changes(game_id uuid,team_id uuid,old_pitcher_id uuid,new_pitcher_id uuid,version bigint);
CREATE TABLE public.swl_game_events(game_id uuid,batting_team_id uuid,version bigint,event_data jsonb);
-- Dobles de prueba: no validan el cálculo real del Box Score.
CREATE FUNCTION public.swl_v57_spectator_box_source(uuid) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('game',jsonb_build_object('id',$1)) $$;
CREATE FUNCTION public.swl_v57_cl_box_evidence(uuid,bigint) RETURNS jsonb LANGUAGE sql AS $$ SELECT '[]'::jsonb $$;
INSERT INTO public.players VALUES ('00000000-0000-0000-0000-000000000001','SWL-TEST','Jugador','Prueba','9');
INSERT INTO public.teams VALUES ('00000000-0000-0000-0000-000000000011','Local'),('00000000-0000-0000-0000-000000000012','Visitante');
INSERT INTO public.swl_live_games VALUES
('00000000-0000-0000-0000-000000000021',now(),'00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000012',7,'IN_PROGRESS',true,false),
('00000000-0000-0000-0000-000000000022',now(),'00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000012',1,'CANCELLED',true,false);
INSERT INTO public.swl_v56_runner_identity VALUES ('00000000-0000-0000-0000-000000000021',7,'00000000-0000-0000-0000-000000000001',NULL,NULL);
INSERT INTO public.swl_v56_challenges SELECT ('00000000-0000-0000-0000-' || lpad((30+n)::text,12,'0'))::uuid, CASE WHEN n=4 THEN '00000000-0000-0000-0000-000000000022'::uuid END,'00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000012',now(),'Estadio ficticio',CASE n WHEN 2 THEN 'PENDING' WHEN 3 THEN 'REJECTED' ELSE 'ACCEPTED' END FROM generate_series(1,4) n;

-- Siete partidos oficiales ficticios, fechas deterministas para probar paginación.
INSERT INTO public.swl_live_games
SELECT ('00000000-0000-0000-0000-' || lpad((100+n)::text,12,'0'))::uuid,
       '2026-01-01 12:00:00+00'::timestamptz + n * interval '1 day',
       '00000000-0000-0000-0000-000000000011'::uuid,
       '00000000-0000-0000-0000-000000000012'::uuid,
       10,'OFFICIAL',false,false
FROM generate_series(1,7) n;
INSERT INTO public.swl_game_lineups(game_id,team_id,pitcher_id,defensive_positions,lineup)
SELECT ('00000000-0000-0000-0000-' || lpad((100+n)::text,12,'0'))::uuid,
       '00000000-0000-0000-0000-000000000012'::uuid,NULL,'{}'::jsonb,
       '[{"player_id":"00000000-0000-0000-0000-000000000001"}]'::jsonb
FROM generate_series(1,7) n;
