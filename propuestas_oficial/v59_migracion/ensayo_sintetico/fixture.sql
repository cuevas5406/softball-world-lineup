\set ON_ERROR_STOP on
DO $guard$ BEGIN
  IF current_database() <> 'swl_v59_migration_isolated' OR current_setting('server_version_num') <> '170011' THEN
    RAISE EXCEPTION 'SWL_ISOLATED_DB_REQUIRED';
  END IF;
END $guard$;
-- Synthetic fixtures only. No connection, credentials, IDs, or rows from either operational project.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA auth;
CREATE SCHEMA swl_private;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
CREATE TABLE public.teams(id uuid PRIMARY KEY,name text NOT NULL,province text NOT NULL);
CREATE TABLE public.players(id uuid PRIMARY KEY);
CREATE TABLE public.rosters(id uuid PRIMARY KEY,team_id uuid REFERENCES public.teams(id) ON DELETE CASCADE,
 player_id uuid REFERENCES public.players(id) ON DELETE CASCADE,UNIQUE(team_id,player_id));
CREATE TABLE public.stadiums(id uuid PRIMARY KEY,name text NOT NULL);
CREATE TABLE public.sponsors(id uuid PRIMARY KEY,name text NOT NULL);
CREATE TABLE public.match_schedules(id uuid PRIMARY KEY);
CREATE TABLE public.game_events(id uuid PRIMARY KEY);
CREATE TABLE swl_private.fixture_managers(team_id uuid REFERENCES public.teams, actor_id uuid PRIMARY KEY);
CREATE FUNCTION public.swl_can_manage_roster(p_team uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM swl_private.fixture_managers m WHERE m.team_id=p_team AND m.actor_id=auth.uid())
$$;
CREATE FUNCTION swl_private.pf_backoffice_require(p_scope text) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
 BEGIN RAISE EXCEPTION 'SYNTHETIC_BACKOFFICE_DISABLED' USING ERRCODE='42501'; END
$$;
-- Substrate for public source 71; this stub creates only a synthetic challenge.
CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text);
CREATE TABLE public.swl_v56_challenges(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),game_id uuid,
 status text,home_team_id uuid,away_team_id uuid);
CREATE FUNCTION public.swl_v56_send_challenge(uuid,uuid,text,timestamptz,text)
 RETURNS public.swl_v56_challenges LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 INSERT INTO public.swl_v56_challenges(home_team_id,away_team_id,status)
 VALUES($1,$2,'PENDING') RETURNING *
$$;
INSERT INTO public.teams VALUES
 ('00000000-0000-4000-8000-000000000001','Fixture team A','Synthetic'),
 ('00000000-0000-4000-8000-000000000002','Fixture team B','Synthetic');
INSERT INTO public.players VALUES('00000000-0000-4000-8000-000000000003');
INSERT INTO public.rosters VALUES('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000003');
INSERT INTO public.stadiums VALUES('00000000-0000-4000-8000-000000000005','Synthetic legacy stadium');
INSERT INTO public.sponsors VALUES('00000000-0000-4000-8000-000000000006','Synthetic legacy sponsor');
INSERT INTO swl_private.fixture_managers VALUES
 ('00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000011'),
 ('00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000012');
