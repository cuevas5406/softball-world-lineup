-- Fixture desechable. Ejecutar en una instancia local nueva.
DO $$ BEGIN
  IF current_database()<>'swl_players_isolated' OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet THEN
    RAISE EXCEPTION 'Se requiere swl_players_isolated en loopback';
  END IF;
END $$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA auth;
CREATE SCHEMA swl_private;
CREATE TABLE auth.users(id uuid PRIMARY KEY, email text, email_confirmed_at timestamptz);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
CREATE TABLE public.teams(id uuid PRIMARY KEY, created_by uuid);
CREATE TABLE public.players(id uuid PRIMARY KEY, universal_id text UNIQUE, first_name text, last_name text,
  jersey_number text, primary_position text, secondary_position text);
CREATE TABLE public.rosters(team_id uuid, player_id uuid, is_refuerzo boolean, removed_at timestamptz);
CREATE TABLE public.team_admins(team_id uuid, user_id uuid, status text);
CREATE TABLE public.team_managers(team_id uuid, user_id uuid, status text, starts_at timestamptz, expires_at timestamptz);
CREATE TABLE swl_private.player_identity(account_id uuid UNIQUE NOT NULL, player_id uuid PRIMARY KEY);
CREATE TABLE swl_private.player_invitation(account_id uuid PRIMARY KEY, player_id uuid UNIQUE, expires_at timestamptz);
CREATE TABLE swl_private.player_link_audit(action text,actor uuid,account_id uuid,player_id uuid,team_id uuid);
CREATE SEQUENCE public.fixture_codes;
CREATE FUNCTION public.swl_can_manage_roster(p_team uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT EXISTS(SELECT FROM public.team_admins WHERE team_id=p_team AND user_id=auth.uid() AND status='active')
$$;
CREATE FUNCTION public.swl_register_player(p_first_name text,p_last_name text,p_jersey_number text,
  p_primary_position text,p_photo_url text) RETURNS TABLE(player_id uuid,universal_id text)
LANGUAGE sql AS $$
 INSERT INTO public.players(id,universal_id,first_name,last_name,jersey_number,primary_position)
 VALUES(gen_random_uuid(),'SWL-'||lpad(nextval('public.fixture_codes')::text,4,'0'),
        p_first_name,p_last_name,p_jersey_number,p_primary_position)
 RETURNING id,players.universal_id
$$;
