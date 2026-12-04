"""Run using psycopg 3 and a fresh PostgreSQL 17 cluster on loopback."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
import time

import psycopg

folder = Path(__file__).resolve().parent
base = folder.parent / "54_v59_privada"
artifact = "SWL-V59-Deshacer-DP-cancelacion"
database = "swl_v59_isolated"
game = "40000000-0000-0000-0000-000000000001"
manager = "20000000-0000-0000-0000-000000000001"
opponent = "20000000-0000-0000-0000-000000000002"
outsider = "20000000-0000-0000-0000-000000000003"
away = "10000000-0000-0000-0000-000000000002"
undo_sql = "SELECT public.swl_v57_undo_last_out(%s,%s)"
cancel_sql = "SELECT public.swl_v57_cancel_game(%s,%s,%s)"
metadata_sql = """
SELECT oid, proowner, proacl, prosecdef, proconfig
FROM pg_proc WHERE oid IN (
 'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure,
 'swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure
) ORDER BY oid"""


def connect(app="swl_dp_fixture"):
    return psycopg.connect(
        host="127.0.0.1", hostaddr="127.0.0.1", port=int(sys.argv[1]),
        dbname=database, user="postgres", autocommit=True,
        application_name=app, connect_timeout=5,
    )


def scalar(conn, sql, params=None):
    return conn.execute(sql, params).fetchone()[0]


def actor(conn, identity):
    scalar(conn, "SELECT set_config('request.jwt.claim.sub',%s,false)", (identity,))


def reject(conn, expected, sql, params):
    try:
        with conn.transaction():
            conn.execute(sql, params)
    except psycopg.Error as error:
        assert error.diag.message_primary == expected, str(error)
    else:
        raise AssertionError(f"Se esperaba {expected}")


def seed(conn, closes_half, *, bottom=False):
    conn.execute("""
    INSERT INTO public.players(id,first_name,last_name)
      SELECT ('60000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,'Fixture',n::text
      FROM generate_series(1,7) n;
    UPDATE public.swl_game_lineups SET lineup=(
      SELECT jsonb_agg(jsonb_build_object('player_id',id) ORDER BY id)
      FROM public.players WHERE id IN (
        '30000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000004'
      ) OR id::text LIKE '60000000-%')
      WHERE team_id='10000000-0000-0000-0000-000000000002'
        AND game_id='40000000-0000-0000-0000-000000000001';
    UPDATE public.swl_game_lineups SET pitcher_id='30000000-0000-0000-0000-000000000001'
      WHERE team_id='10000000-0000-0000-0000-000000000001'
        AND game_id='40000000-0000-0000-0000-000000000001';
    INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order)
      VALUES('40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002',1);
    UPDATE public.swl_live_games SET outs=0, balls=2, strikes=1, away_runs=2, away_innings='[2]',
      bases_state='{"first":true,"second":false,"third":true}',
      swl_base_players=ARRAY['30000000-0000-0000-0000-000000000004'::uuid,NULL,
        '60000000-0000-0000-0000-000000000001'::uuid]
      WHERE id='40000000-0000-0000-0000-000000000001';
    INSERT INTO public.swl_v56_runner_identity(game_id,game_version,first_player_id,third_player_id)
      SELECT id,version,swl_base_players[1],swl_base_players[3] FROM public.swl_live_games
      WHERE id='40000000-0000-0000-0000-000000000001';
    """)
    if closes_half:
        conn.execute("UPDATE public.swl_live_games SET outs=1 WHERE id=%s", (game,))
    if bottom:
        conn.execute("""
          UPDATE public.swl_live_games SET inning=2, is_top=false,
            home_team_id=away_team_id, away_team_id=home_team_id,
            home_manager_id=away_manager_id, away_manager_id=home_manager_id,
            home_runs=away_runs, away_runs=home_runs,
            home_innings='[0,2]', away_innings='[0,0]'
          WHERE id=%s
          """, (game,))
    actor(conn, manager)
    before = board(conn)
    result = scalar(conn, """
      SELECT public.swl_v59_record_fielding_play(%s,0,'DOUBLE_PLAY',
        '30000000-0000-0000-0000-000000000003',
        '{"source":1,"advances":{"3":0},"third_out":"TIME"}',
        '[{"player_id":"30000000-0000-0000-0000-000000000001","position":"P","putouts":1,"assist":true,"errors":0},
          {"player_id":"30000000-0000-0000-0000-000000000002","position":"1B","putouts":1,"assist":false,"errors":0}]')
      """, (game,))
    assert result["version"] == 1
    inning, top, runs = conn.execute("""
      SELECT inning,is_top,CASE WHEN %s THEN home_runs ELSE away_runs END
      FROM public.swl_live_games WHERE id=%s""", (bottom, game)).fetchone()
    assert runs == 3
    assert top == (closes_half if bottom else not closes_half)
    assert inning == (3 if bottom else 1)
    assert len(scalar(conn, "SELECT public.swl_v59_event_fielding(%s,1)", (game,))["1"]) == 2
    return before


def board(conn):
    return scalar(conn, """
    SELECT jsonb_build_array(inning,is_top,status,outs,balls,strikes,bases_state,swl_base_players,
      home_runs,away_runs,home_innings,away_innings,home_hits,away_hits,home_errors,away_errors)
    FROM public.swl_live_games WHERE id=%s""", (game,))


def cancellation(conn, decision=None):
    actor(conn, manager)
    conn.execute(cancel_sql, (game, 1, "CANCEL_REQUEST"))
    if decision:
        actor(conn, opponent)
        conn.execute(cancel_sql, (game, 2, decision))
    actor(conn, manager)
    return 3 if decision else 2


def restored(conn, before, current, pending):
    assert board(conn) == before
    assert scalar(conn, "SELECT swl_cancel_requested_by::text FROM public.swl_live_games WHERE id=%s", (game,)) == pending
    assert scalar(conn, "SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s", (game, away)) == 1
    assert scalar(conn, """
      SELECT count(*) FROM public.swl_v56_runner_identity WHERE game_id=%s AND game_version=%s
      AND first_player_id='30000000-0000-0000-0000-000000000004'
      AND third_player_id='60000000-0000-0000-0000-000000000001'""", (game, current + 1)) == 1
    assert scalar(conn, "SELECT count(*) FROM public.swl_v56_pitching_events WHERE game_id=%s", (game,)) == 0
    undo_event = scalar(conn, """
      SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=%s AND event_type='UNDO_OUT'
      """, (game, current + 1))
    assert (undo_event["reverts_version"], undo_event["previous_version"]) == (1, current)
    assert scalar(conn, "SELECT public.swl_v59_event_fielding(%s,%s)", (game, current + 1)) == {}
    assert scalar(conn, """
      SELECT count(*) FROM swl_private.v59_fielding_event f JOIN public.swl_game_events e ON e.id=f.event_id
      WHERE e.game_id=%s AND e.version=1 AND e.event_type='DOUBLE_PLAY'""", (game,)) == 1


def setup(conn):
    print("PostgreSQL", scalar(conn, "SHOW server_version"))
    baseline = subprocess.check_output([sys.executable, str(base / "armar_ensayo.py")], text=True)
    fixture, regression = baseline.split("\nBEGIN;\n", 1)
    conn.execute(fixture.split("\n", 1)[1], prepare=False)
    results = conn.execute("BEGIN;\n" + regression, prepare=False)
    markers = set()
    while True:
        if results.description:
            markers.update(row[0] for row in results.fetchall() if isinstance(row[0], str))
        if not results.nextset():
            break
    assert "SWL_V59_PRIVATE_ROLLBACK_VERIFIED" in markers
    print("OK línea base V5.9: regresiones históricas y rollback")
    conn.execute((base / "SWL-V59-candidato-LAB.sql").read_text(), prepare=False)
    conn.execute("ALTER TABLE public.swl_game_events ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY")
    conn.execute(subprocess.check_output(
        [sys.executable, str(base / "armar_ensayo.py"), "--concurrencia"], text=True,
    ), prepare=False)
    conn.execute("""
    ALTER TABLE public.swl_live_games ADD CONSTRAINT swl_live_games_status_check
      CHECK(status IN ('SCHEDULED','IN_PROGRESS','FINAL','OFFICIAL'));
    DROP TABLE public.swl_v56_runner_identity;
    CREATE TABLE public.swl_v56_runner_identity(
      game_id uuid PRIMARY KEY REFERENCES public.swl_live_games(id) ON DELETE CASCADE,
      game_version bigint NOT NULL, first_player_id uuid, second_player_id uuid,
      third_player_id uuid, updated_at timestamptz NOT NULL DEFAULT now()
    );
    REVOKE ALL ON FUNCTION swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)
      FROM PUBLIC, anon, authenticated, service_role;
    REVOKE ALL ON FUNCTION public.swl_v57_undo_last_out(uuid,bigint) FROM PUBLIC, anon, service_role;
    GRANT EXECUTE ON FUNCTION public.swl_v57_undo_last_out(uuid,bigint) TO authenticated;
    """)
    conn.execute((folder.parent / "27_v57_cancelar_partido.sql").read_text(), prepare=False)


def race(conn):
    before = seed(conn, True)
    version = cancellation(conn, "CANCEL_REJECT")

    def second():
        with connect("swl_dp_second") as rival:
            actor(rival, manager)
            reject(rival, "GAME_STATE_CHANGED", undo_sql, (game, version))

    with ThreadPoolExecutor(max_workers=1) as pool:
        with conn.transaction():
            scalar(conn, undo_sql, (game, version))
            waiting = pool.submit(second)
            for _ in range(100):
                conn.execute("SELECT pg_stat_clear_snapshot()")
                if scalar(conn, """
                  SELECT EXISTS(SELECT FROM pg_stat_activity
                  WHERE application_name='swl_dp_second' AND wait_event_type='Lock')"""):
                    break
                time.sleep(0.04)
            else:
                raise AssertionError("La segunda sesión debía esperar la fila bloqueada")
        waiting.result(timeout=10)
    restored(conn, before, version, None)
    print("OK concurrencia: segunda sesión bloqueada, versión obsoleta y una sola reversión")


def main():
    with connect() as conn:
        setup(conn)
        before_acl = conn.execute(metadata_sql).fetchall()
        for closes_half, error in [(False, "ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE"),
                                    (True, "NOT_BATTING_MANAGER")]:
            with conn.transaction(force_rollback=True):
                seed(conn, closes_half)
                version = cancellation(conn, "CANCEL_REJECT")
                reject(conn, error, undo_sql, (game, version))
        print("OK reproducción del fallo con las funciones previas")
        candidate = (folder / f"{artifact}-transaccion-LAB.sql").read_text()
        source_hashes = scalar(conn, """
          SELECT array_agg(md5(prosrc) ORDER BY oid) FROM pg_proc WHERE oid IN (
            'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure,
            'swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure)
          """)
        conn.execute(candidate.removesuffix("COMMIT;\n") + "ROLLBACK;", prepare=False)
        assert conn.execute(metadata_sql).fetchall() == before_acl
        assert scalar(conn, """
          SELECT array_agg(md5(prosrc) ORDER BY oid) FROM pg_proc WHERE oid IN (
            'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure,
            'swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure)
          """) == source_hashes
        print("OK rollback transaccional: cuerpos y metadatos originales")
        conn.execute(candidate, prepare=False)
        assert conn.execute(metadata_sql).fetchall() == before_acl
        assert scalar(conn, """
          SELECT has_function_privilege('authenticated','public.swl_v57_undo_last_out(uuid,bigint)','EXECUTE')
          AND NOT has_function_privilege('anon','public.swl_v57_undo_last_out(uuid,bigint)','EXECUTE')
          AND NOT has_function_privilege('authenticated',
            'swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)','EXECUTE')
          """)
        with conn.transaction(force_rollback=True):
            before = seed(conn, True)
            scalar(conn, undo_sql, (game, 1))
            restored(conn, before, 1, None)
        print("OK regresión: Deshacer doble play inmediato")
        for closes_half, decision in [(False, None), (True, "CANCEL_REJECT")]:
            with conn.transaction(force_rollback=True):
                before = seed(conn, closes_half)
                version = cancellation(conn, decision)
                reject(conn, "GAME_STATE_CHANGED", undo_sql, (game, 1))
                actor(conn, opponent)
                reject(conn, "DP_UNDO_NOT_ALLOWED", undo_sql, (game, version))
                actor(conn, outsider)
                reject(conn, "DP_UNDO_NOT_ALLOWED", undo_sql, (game, version))
                actor(conn, manager)
                with conn.transaction(force_rollback=True):
                    conn.execute("UPDATE public.team_admins SET revoked_at=now() WHERE team_id=%s", (away,))
                    reject(conn, "DP_UNDO_NOT_ALLOWED", undo_sql, (game, version))
                conn.execute("SET LOCAL ROLE authenticated")
                result = scalar(conn, undo_sql, (game, version))
                conn.execute("RESET ROLE")
                assert result["version"] == version + 1
                restored(conn, before, version, None if decision else manager)
                assert scalar(conn, "SELECT count(*) FROM public.swl_v57_cancel_decisions WHERE game_id=%s", (game,)) == version - 1
                reject(conn, "ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE", undo_sql, (game, version + 1))
                if not decision:
                    actor(conn, opponent)
                    reject(conn, "CANCEL_STALE_VERSION", cancel_sql, (game, version, "CANCEL_ACCEPT"))
                print(f"OK restauración completa: cambio de mitad={closes_half}, rechazo={bool(decision)}")
        with conn.transaction(force_rollback=True):
            before = seed(conn, True, bottom=True)
            version = cancellation(conn, "CANCEL_REJECT")
            scalar(conn, undo_sql, (game, version))
            restored(conn, before, version, None)
        print("OK cambio de entrada: baja de la segunda a alta de la tercera y vuelta")
        with conn.transaction(force_rollback=True):
            seed(conn, False)
            version = cancellation(conn, "CANCEL_REJECT")
            with conn.transaction(force_rollback=True):
                # Versiones sin prueba positiva de que fueran administrativas.
                conn.execute("UPDATE public.swl_live_games SET version=4 WHERE id=%s", (game,))
                reject(conn, "ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE", undo_sql, (game, 4))
            scalar(conn, """
              SELECT public.swl_v57_defensive_error(%s,%s,'ERROR',
                '30000000-0000-0000-0000-000000000004',
                '{"p_batter_id":"30000000-0000-0000-0000-000000000004","p_batter_base":1}')
              """, (game, version))
            assert scalar(conn, """
              SELECT event_type FROM public.swl_game_events WHERE game_id=%s AND version=%s
              """, (game, version + 1)) == "ERROR"
            reject(conn, "ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE", undo_sql, (game, version + 1))
        with conn.transaction(force_rollback=True):
            seed(conn, False)
            version = cancellation(conn, "CANCEL_ACCEPT")
            reject(conn, "GAME_STATE_CHANGED", undo_sql, (game, version))
        print("OK bloqueos: versión obsoleta o sin auditoría, jugada nueva, cancelación aceptada y permisos")
        race(conn)
        revert = (folder / f"{artifact}-reversion-LAB.sql").read_text()
        conn.execute(revert, prepare=False)
        assert conn.execute(metadata_sql).fetchall() == before_acl
        assert scalar(conn, """
           SELECT count(*) FROM public.swl_game_events WHERE game_id=%s AND event_type='UNDO_OUT'
           """, (game,)) == 1
        assert scalar(conn, "SELECT count(*) FROM public.swl_v57_cancel_decisions WHERE game_id=%s", (game,)) == 2
        assert scalar(conn, "SELECT count(*) FROM swl_private.v59_fielding_event") == 1
        print("OK reversión posterior: funciones originales, ACL y evidencia deportiva/administrativa conservadas")


if __name__ == "__main__":
    main()
