"""PostgreSQL local. Copies the two previously fingerprinted engine bodies."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import sys

import psycopg

folder = Path(__file__).resolve().parent
team, away, player, actor, opponent, game = [
    f"00000000-0000-4000-8000-{i:012d}" for i in range(1, 7)
]


def connect():
    db = psycopg.connect(host="127.0.0.1", dbname="swl_players_isolated",
                         port=int(sys.argv[1]), user="postgres", autocommit=True)
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    return db


with connect() as db:
    db.execute("""
      CREATE ROLE anon NOLOGIN;
      CREATE ROLE authenticated NOLOGIN;
      CREATE ROLE service_role NOLOGIN;
      CREATE SCHEMA auth;
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$
        SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
      $$;
      CREATE TABLE public.players(id uuid PRIMARY KEY, universal_id text, first_name text,
        last_name text, jersey_number text, primary_position text, secondary_position text,
        photo_url text);
      CREATE TABLE public.rosters(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        team_id uuid, player_id uuid, is_refuerzo boolean, removed_at timestamptz,
        assigned_at timestamptz DEFAULT now());
      CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY, status text, version bigint,
        is_top boolean, home_team_id uuid, away_team_id uuid, home_manager_id uuid,
        away_manager_id uuid, balls integer DEFAULT 0, strikes integer DEFAULT 2,
        inning integer DEFAULT 1, updated_at timestamptz, swl_base_players uuid[], bases_state jsonb);
      CREATE TABLE public.swl_game_events(game_id uuid,actor_id uuid,batting_team_id uuid,
        inning integer,is_top boolean,event_type text,event_data jsonb,version bigint);
      CREATE TABLE public.swl_game_lineups(game_id uuid,team_id uuid,lineup jsonb,pitcher_id uuid);
      CREATE TABLE public.swl_game_batting_turns(game_id uuid,team_id uuid,next_order integer);
      CREATE TABLE public.fixture_events(version bigint PRIMARY KEY, batter uuid, action text);
      CREATE TABLE public.fixture_managers(team uuid PRIMARY KEY, actor uuid);
      CREATE FUNCTION public.swl_can_manage_roster(team_id uuid) RETURNS boolean LANGUAGE sql AS $$
        SELECT EXISTS (SELECT FROM public.fixture_managers WHERE team=team_id AND actor=auth.uid())
      $$;
      CREATE FUNCTION public.swl_v53_record_plate_action(p_game_id uuid,p_expected_version bigint,
        p_action text,p_batter_id uuid) RETURNS jsonb LANGUAGE plpgsql AS $$
      BEGIN
        UPDATE public.swl_live_games SET version=version+1,balls=balls+1 WHERE id=p_game_id;
        INSERT INTO public.fixture_events VALUES(p_expected_version+1,p_batter_id,p_action);
        RETURN '{}'::jsonb;
      END $$;
      CREATE FUNCTION public.swl_v56_track_base_players(public.swl_live_games,text,uuid,int,int,int,int)
        RETURNS void LANGUAGE plpgsql AS $$ BEGIN END $$;
      CREATE FUNCTION public.swl_v56_accumulate_pitching(public.swl_live_games,uuid,text)
        RETURNS void LANGUAGE plpgsql AS $$ BEGIN END $$;
      CREATE FUNCTION public.swl_v56_close_after_play(public.swl_live_games)
        RETURNS void LANGUAGE plpgsql AS $$ BEGIN END $$;
      CREATE FUNCTION public.swl_v56_base_occupancy(jsonb)
        RETURNS boolean[] LANGUAGE sql AS $$ SELECT ARRAY[false,false,false] $$;
      CREATE FUNCTION public.swl_v57_attach_scoring_players(public.swl_live_games,text,uuid[])
        RETURNS void LANGUAGE plpgsql AS $$ BEGIN END $$;
    """)
    db.execute((folder / "fixture_motor.sql").read_text())
    db.execute("INSERT INTO public.fixture_managers VALUES (%s,%s),(%s,%s)", (team,actor,away,opponent))
    db.execute("INSERT INTO public.players VALUES (%s,'SWL-01','Jugador','Sintético','2','DH','1B',NULL)", (player,))
    db.execute("INSERT INTO public.rosters(team_id,player_id) VALUES (%s,%s)", (team,player))
    db.execute("INSERT INTO public.swl_game_lineups VALUES (%s,%s,jsonb_build_array(jsonb_build_object('player_id',%s::text,'batting_order',1)),NULL)", (game,team,player))
    db.execute("INSERT INTO public.swl_live_games(id,status,version,is_top,home_team_id,away_team_id,home_manager_id,away_manager_id) VALUES (%s,'IN_PROGRESS',0,false,%s,%s,%s,%s)", (game,team,away,actor,opponent))
    db.execute((folder / "instalacion.sql").read_text())

    def play(player_account):
        with connect() as session:
            session.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (player_account,))
            session.execute("SET ROLE authenticated")
            try:
                return session.execute("SELECT public.swl_v59_record_basic_play(%s,0,'BALL')", (game,)).fetchone()[0]
            except psycopg.Error as error:
                return error.sqlstate

    assert play(opponent) == "42501"
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(play, [actor,actor]))
    assert results.count("P0001") == 1
    result = next(value for value in results if isinstance(value,dict))
    assert result["version"] == 1 and result["balls"] == 1
    assert db.execute("SELECT count(*) FROM public.fixture_events").fetchone()[0] == 1
    db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (actor,))
    db.execute("SET ROLE authenticated")
    assert db.execute("SELECT first_name,secondary_position FROM public.swl_v59_official_roster(%s)", (team,)).fetchone() == ("Jugador","1B")
    try:
        db.execute("SELECT * FROM public.swl_v59_official_roster(%s)", (away,))
        raise AssertionError("Expected roster denial")
    except psycopg.errors.InsufficientPrivilege:
        pass
    foul = db.execute("SELECT public.swl_v59_record_basic_play(%s,1,'FOUL')", (game,)).fetchone()[0]
    assert foul["version"] == 2 and foul["strikes"] == 2
    db.execute("RESET ROLE")
    assert db.execute("SELECT event_type,event_data->>'plate_appearance_completed' FROM public.swl_game_events").fetchone() == ("FOUL","false")
    db.execute((folder / "reversion.sql").read_text())
    assert db.execute("SELECT count(*) FROM public.fixture_events").fetchone()[0] == 1
    assert db.execute("SELECT to_regprocedure('public.swl_v59_record_basic_play(uuid,bigint,text)') IS NULL").fetchone()[0]
    print("OK 17.11: two concurrent clients, one play, permission rejection, official snapshot, independent roster and preserving rollback")
