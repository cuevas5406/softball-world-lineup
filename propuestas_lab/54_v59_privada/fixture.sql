-- Esquema sintético para ensayar la propuesta. Ejecutar solo con autorización.
DO $fixture$
BEGIN
  IF current_database() <> 'swl_v59_isolated' OR to_regclass('public.swl_live_games') IS NOT NULL THEN
    RAISE EXCEPTION 'El ensayo requiere una base vacía llamada swl_v59_isolated';
  END IF;
END;
$fixture$;

CREATE SCHEMA auth;
CREATE SCHEMA swl_private;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $fixture$
  SELECT nullif(current_setting('request.jwt.claim.sub', true),'')::uuid
$fixture$;
CREATE TABLE public.teams(id uuid PRIMARY KEY, name text);
CREATE TABLE public.players (
  id uuid PRIMARY KEY,
  first_name text, last_name text, jersey_number text, universal_id text,
  primary_position text, secondary_position text, photo_url text
);
CREATE TABLE swl_private.player_identity (
  player_id uuid PRIMARY KEY REFERENCES public.players(id),
  account_id uuid UNIQUE REFERENCES auth.users(id)
);

CREATE TABLE public.swl_live_games (
  id uuid PRIMARY KEY,
  game_pin text, status text, created_at timestamptz, version bigint,
  inning integer, is_top boolean, swl_finish_reason text,
  swl_regulation_innings integer, swl_cl_capture_enabled boolean,
  home_team_id uuid, away_team_id uuid, home_manager_id uuid, away_manager_id uuid,
  home_runs integer, away_runs integer, home_hits integer, away_hits integer,
  home_errors integer, away_errors integer, home_innings jsonb, away_innings jsonb
);
CREATE TABLE public.swl_game_lineups (
  game_id uuid, team_id uuid, pitcher_id uuid, defensive_positions jsonb,
  designated_hitter_id uuid, lineup jsonb, PRIMARY KEY (game_id, team_id)
);
CREATE TABLE public.swl_game_events (
  id bigint PRIMARY KEY,
  game_id uuid, version bigint, actor_id uuid, batting_team_id uuid,
  inning integer, is_top boolean, event_type text, event_data jsonb, UNIQUE(game_id,version)
);
CREATE TABLE public.swl_v56_pitcher_changes (
  game_id uuid, version bigint, team_id uuid, old_pitcher_id uuid, new_pitcher_id uuid
);
CREATE TABLE public.swl_v56_pitching_events (
  game_id uuid, version bigint, pitcher_id uuid, outs integer,
  hits integer, walks integer, strikes_out integer
);

CREATE FUNCTION public.swl_v56_lock_batting_turn(p_game_id uuid, p_expected_version bigint)
RETURNS public.swl_live_games LANGUAGE plpgsql SET search_path='' AS $fixture$
DECLARE g public.swl_live_games%ROWTYPE;
BEGIN
  SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
  IF auth.uid() IS DISTINCT FROM (CASE WHEN g.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
      OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'FIXTURE_WRONG_MANAGER' USING ERRCODE='42501';
  END IF;
  IF g.version <> p_expected_version OR g.status <> 'IN_PROGRESS' THEN
    RAISE EXCEPTION 'FIXTURE_STALE_SCORE' USING ERRCODE='40001';
  END IF;
  RETURN g;
END;
$fixture$;

-- Dobles del motor. Simulan su contrato de versión, inserción y crédito
-- colectivo. Las reglas completas se verifican por separado con las RPC reales.
CREATE FUNCTION swl_private.fixture_play(p_game_id uuid,p_version bigint,p_action text,p_outs integer)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $fixture$
DECLARE g public.swl_live_games%ROWTYPE;
BEGIN
  g := public.swl_v56_lock_batting_turn(p_game_id,p_version);
  UPDATE public.swl_live_games
  SET version=g.version+1,
      home_errors=home_errors+CASE WHEN p_action='ERROR' AND g.is_top THEN 1 ELSE 0 END,
      away_errors=away_errors+CASE WHEN p_action='ERROR' AND NOT g.is_top THEN 1 ELSE 0 END
  WHERE id=g.id;
  INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
  VALUES(g.id,g.version+1,auth.uid(),CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END,g.inning,g.is_top,
    CASE WHEN p_action='HIT_WITH_OUT' THEN 'HIT' ELSE p_action END,
    jsonb_build_object('outs_added',p_outs));
END;
$fixture$;

CREATE FUNCTION public.swl_v56_record_plate_action(uuid,bigint,text,uuid)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,$3,1) $fixture$;
CREATE FUNCTION public.swl_v57_double_play(uuid,bigint,integer)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,'DOUBLE_PLAY',2) $fixture$;
CREATE FUNCTION public.swl_v57_double_play_advanced(uuid,bigint,integer,jsonb,text)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,'DOUBLE_PLAY',2) $fixture$;
CREATE FUNCTION public.swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,'ERROR',0) $fixture$;
CREATE FUNCTION public.swl_v57_defensive_error_with_cl(uuid,bigint,text,uuid,jsonb)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,'ERROR',1) $fixture$;
CREATE FUNCTION public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,$3,1) $fixture$;
CREATE FUNCTION public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)
RETURNS void LANGUAGE sql AS $fixture$ SELECT swl_private.fixture_play($1,$2,$3,1) $fixture$;
CREATE FUNCTION public.swl_v57_cl_box_evidence(uuid,bigint)
RETURNS jsonb LANGUAGE sql AS $fixture$ SELECT '[]'::jsonb $fixture$;

ALTER TABLE public.swl_game_events ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.swl_game_events TO anon, authenticated;
CREATE POLICY fixture_public_events ON public.swl_game_events
  FOR SELECT TO anon, authenticated USING (true);

-- Dependencias mínimas para ejecutar dos triggers versionados sin LAB.
ALTER TABLE public.swl_live_games ADD COLUMN swl_knockout_pending jsonb;
CREATE TABLE public.team_admins (team_id uuid NOT NULL, user_id uuid NOT NULL, active boolean NOT NULL);
CREATE TABLE public.team_managers (team_id uuid NOT NULL, user_id uuid NOT NULL);
CREATE FUNCTION public.swl_can_manage_roster(p_team uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path='' AS $fixture$
  SELECT EXISTS (SELECT FROM public.team_admins WHERE team_id=p_team AND user_id=auth.uid() AND active)
$fixture$;
