"""Ensayo de propuestas 87 y 88 en PostgreSQL 17.11 desechable, siempre en loopback."""
from pathlib import Path

folder = Path(__file__).resolve().parent
root = folder.parent
prior = root / "85_pf11_fichas_sinteticas" / "ensayo.py"
# Reuse the fixture's full setup through the installed public projections.
namespace = {"__file__": str(prior)}
source = prior.read_text()
boundary = '    conn.execute("""\n      CREATE FUNCTION public.swl_push_dispatch_tick()'
assert source.count(boundary) == 1
exec(compile(source.split(boundary, 1)[0], str(prior), "exec"), namespace)
base = namespace["base"]
game = base.game
home = "10000000-0000-0000-0000-000000000001"
pitcher = "30000000-0000-0000-0000-000000000001"
batter = "30000000-0000-0000-0000-000000000003"
first = "30000000-0000-0000-0000-000000000002"
reversal = root / "88_pf13_tercer_out"

with base.connect() as conn:
    for prefix in ("67_", "76_", "79_", "80_"):
        candidate = next(root.glob(prefix + "*/instalacion.sql"))
        conn.execute(candidate.read_text())
    before = conn.execute("SELECT oid,md5(prosrc),proacl FROM pg_proc WHERE proname IN "
                          "('swl_v59_record_fielding_play','swl_v59_fan_game','swl_v59_spectator_box_source') ORDER BY oid").fetchall()
    conn.execute((folder / "instalacion.sql").read_text())
    with conn.transaction(force_rollback=True):
        base.actor(conn, base.manager)
        conn.execute("UPDATE public.swl_game_lineups SET pitcher_id=%s,defensive_positions=jsonb_build_object(%s::text,'1B') WHERE game_id=%s AND team_id=%s",
                     (pitcher, first, game, home))
        play = """SELECT public.swl_v59_record_fielding_play(%s,0,'OUT',%s,
                  jsonb_build_object('swl_fielding_route',%s::jsonb), jsonb_build_array(
                    jsonb_build_object('player_id',%s::uuid,'position','P','putouts',0,'assist',true,'errors',0),
                    jsonb_build_object('player_id',%s::uuid,'position','1B','putouts',1,'assist',false,'errors',0)))"""
        base.reject(conn, "PF87_INVALID_ROUTE", play, (game, batter, '["P","SS"]', pitcher, first))
        assert base.scalar(conn, "SELECT version FROM public.swl_live_games WHERE id=%s", (game,)) == 0
        base.scalar(conn, play, (game, batter, '["P","1B"]', pitcher, first))
        for rpc in ("swl_v59_fan_game", "swl_v59_spectator_box_source"):
            snapshot = base.scalar(conn, f"SELECT public.{rpc}(%s)", (game,))
            event = snapshot["events"][-1]["event_data"]
            assert event["swl_fielding_route"] == ["P", "1B"]
            assert sum(c["putouts"] for c in event["fielding_credits"]) == 1
    conn.execute((folder / "reversion.sql").read_text())
    assert before == conn.execute("SELECT oid,md5(prosrc),proacl FROM pg_proc WHERE proname IN "
                                 "('swl_v59_record_fielding_play','swl_v59_fan_game','swl_v59_spectator_box_source') ORDER BY oid").fetchall()
    print("OK 87: secuencia, rechazo atómico, ambas proyecciones y reversión exacta")

    # Use the archived V5.6 wrapper with exact production body fingerprint.
    archived = (root / "83_piloto_motor_roster" / "fixture_motor.sql").read_text()
    conn.execute("DROP FUNCTION public.swl_v56_record_plate_action(uuid,bigint,text,uuid)")
    conn.execute(archived[archived.index("CREATE FUNCTION public.swl_v56_record_plate_action"):])
    conn.execute((reversal / "instalacion.sql").read_text())
    with conn.transaction(force_rollback=True):
        base.actor(conn, base.manager)
        conn.execute("UPDATE public.swl_game_lineups SET pitcher_id=%s WHERE game_id=%s AND team_id=%s", (pitcher,game,home))
        conn.execute("UPDATE public.swl_live_games SET outs=2,balls=1,strikes=1 WHERE id=%s", (game,))
        conn.execute("INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order) VALUES(%s,%s,1)",
                     (game, base.away))
        conn.execute("""INSERT INTO public.swl_v56_runner_identity(game_id,game_version,first_player_id)
                        VALUES(%s,0,%s)""", (game,batter))
        conn.execute("""
          CREATE FUNCTION public.swl_v53_record_plate_action(
            p_game_id uuid,p_expected_version bigint,p_action text,p_batter_id uuid
          ) RETURNS jsonb LANGUAGE plpgsql AS $fake$
          DECLARE g public.swl_live_games%ROWTYPE;
          BEGIN
            SELECT * INTO g FROM public.swl_live_games WHERE id=p_game_id;
            UPDATE public.swl_live_games SET is_top=NOT g.is_top,version=g.version+1,outs=0,
              balls=0,strikes=0,bases_state='{"first":false}' WHERE id=g.id;
            UPDATE public.swl_game_batting_turns SET next_order=2 WHERE game_id=g.id
              AND team_id=g.away_team_id;
            INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
            VALUES(g.id,g.version+1,auth.uid(),g.away_team_id,g.inning,g.is_top,p_action,
              jsonb_build_object('scope','basic_counters','batter_id',p_batter_id));
            RETURN jsonb_build_object('version',g.version+1);
          END $fake$;
          CREATE OR REPLACE FUNCTION public.swl_v56_track_base_players(
            public.swl_live_games,text,uuid,integer,integer,integer,integer
          ) RETURNS void LANGUAGE sql AS $fake$
            DELETE FROM public.swl_v56_runner_identity WHERE game_id=$1.id
          $fake$;
        """)
        prior_board = base.board(conn)
        base.scalar(conn, "SELECT public.swl_v56_record_plate_action(%s,0,'OUT',%s)", (game,batter))
        assert base.scalar(conn, "SELECT event_data->>'third_out_undo_available' FROM public.swl_game_events WHERE game_id=%s AND version=1", (game,)) == 'true'
        event_id = base.scalar(conn, "SELECT id FROM public.swl_game_events WHERE game_id=%s AND version=1", (game,))
        conn.execute("""INSERT INTO swl_private.v59_fielding_event(event_id,credits)
                     VALUES(%s,jsonb_build_array(jsonb_build_object('player_id',%s::uuid,'position','P','putouts',1,'assist',false,'errors',0)))""",
                     (event_id, pitcher))
        base.actor(conn, base.opponent)
        base.reject(conn, "THIRD_OUT_UNDO_NOT_ALLOWED", base.undo_sql, (game, 1))
        base.actor(conn, base.manager)
        assert base.scalar(conn, base.undo_sql, (game, 1))["version"] == 2
        assert base.board(conn) == prior_board
        assert conn.execute("SELECT first_player_id::text,game_version FROM public.swl_v56_runner_identity WHERE game_id=%s", (game,)).fetchone() == (batter,2)
        assert base.scalar(conn, "SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s", (game,base.away)) == 1
        assert base.scalar(conn, "SELECT swl_private.v59_visible_fielding(%s,%s)", (event_id,game)) == []
        assert base.scalar(conn, "SELECT count(*) FROM swl_private.v59_fielding_event WHERE event_id=%s", (event_id,)) == 1
        base.reject(conn, "GAME_STATE_CHANGED", base.undo_sql, (game, 1))
    conn.execute((reversal / "reversion.sql").read_text())
    assert base.scalar(conn, "SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure") == "cfd3ff4b731ba0343bacf24298ee94fe"
    assert base.scalar(conn, "SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure") == "d44045a26e19a6d5345d541796d01c57"
    print("OK 88: estado previo sintético, permisos, versión obsoleta, créditos y reversión exacta")
