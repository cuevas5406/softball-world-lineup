"""Ensaya la ruta de anotación con funciones archivadas y jugadores sintéticos."""

import json
import sys
from pathlib import Path

from psycopg.types.json import Jsonb

ROOT = Path(__file__).resolve().parent.parent


def verify_scenario(db, motor, batting_base, destinations, runners, expected_outs):
    fixture = motor.fixture
    base = motor.base
    game = fixture.game
    batter = fixture.batter
    fixture.seed(db, outs=0, occupied=0 if destinations[0] is None else 3)
    # El fixture de Deshacer inicia con dos carreras previas. Este escenario
    # inicia en cero porque concilia contra las únicas jugadas del historial.
    db.execute(
        "UPDATE public.swl_live_games SET away_runs=0,away_innings='[0]' WHERE id=%s",
        (game,),
    )
    before = base.board(db)
    data = {
        "p_batter_id": batter,
        "p_batter_base": batting_base,
        **dict(zip(("p_first_to", "p_second_to", "p_third_to"), destinations, strict=True)),
    }
    result = base.scalar(
        db, "SELECT public.swl_v57_batted_ball(%s,0,'HIT_WITH_OUT',%s,%s)",
        (game, batter, Jsonb(data)),
    )
    assert result["version"] == 1
    scoring_players = set(runners)
    if batting_base == 4:
        scoring_players.add(batter)
    count = len(scoring_players)

    event = base.scalar(db, """
        SELECT event_data FROM public.swl_game_events
        WHERE game_id=%s AND version=1 AND event_type='HIT'
    """, (game,))
    assert event["runs"] == event["rbi"] == count
    assert set(event["scoring_player_ids"]) == scoring_players
    assert len(event["scoring_player_ids"]) == count
    assert base.scalar(db, "SELECT away_runs FROM public.swl_live_games WHERE id=%s", (game,)) == count
    pitching = base.scalar(db, """
        SELECT jsonb_build_array(outs,hits)
        FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1
    """, (game,))
    assert pitching == [expected_outs, 1]

    official_batting = """
        SELECT player_id::text,h,hr,rbi,r
        FROM swl_private.game_batting(%s,NULL::uuid) WHERE team_id=%s
    """
    assert not db.execute(official_batting, (game, fixture.away)).fetchall()
    # Solo el fixture cambia a OFFICIAL para comprobar la lectura consolidada.
    db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s", (game,))
    stats = {row[0]: row[1:] for row in db.execute(official_batting, (game, fixture.away)).fetchall()}
    assert stats[batter] == (1, int(batting_base == 4), count, int(batter in scoring_players))
    assert sum(row[2] for row in stats.values()) == count
    assert {player for player, row in stats.items() if row[3] == 1} == scoring_players
    assert all(row[3] is not None for row in stats.values())

    if expected_outs == 0:
        db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s", (game,))
        assert base.scalar(db, fixture.undo, (game, 1))["version"] == 2
        assert base.board(db) == before
        db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s", (game,))
        assert not db.execute(official_batting, (game, fixture.away)).fetchall()


def main():
    if (len(sys.argv) != 3 or sys.argv[1] != "--authorized-isolated"
            or not sys.argv[2].isdigit() or not 1 <= int(sys.argv[2]) <= 65535):
        raise SystemExit("Uso autorizado: ensayo_creditos_juegos_nuevos.py --authorized-isolated PORT")
    del sys.argv[1]
    sys.path.insert(0, str(ROOT / "102_deshacer_hit"))
    import ensayo_motor_real as motor

    fixture = motor.fixture
    base = motor.base
    archived = json.loads(
        (ROOT / "103_motor_jugadas_compuestas" / "motor_lab_metadatos.json").read_text()
    )
    functions = {row["function_name"]: row for row in archived["functions"]}

    with base.connect("swl_awards_game_credits_isolated") as db:
        assert base.scalar(db, "SELECT current_database()") == "swl_v59_isolated"
        assert base.scalar(db, "SHOW server_version_num") == "170011"
        assert base.scalar(db, "SELECT host(inet_server_addr())") == "127.0.0.1"
        assert base.scalar(db, "SELECT to_regclass('public.swl_live_games') IS NULL")
        base.setup(db)
        motor.load_motor(db)
        for name in ("swl_v57_batted_ball", "game_batting"):
            item = functions[name]
            db.execute(item["definition"])
            assert base.scalar(
                db, "SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",
                (item["signature"],),
            ) == item["body_md5"]
        db.execute((ROOT / "102_deshacer_hit" / "instalacion.sql").read_text(), prepare=False)
        cases = [
            (4, (None, None, None), (), 0),
            (4, (0, 0, 0), fixture.runners, 0),
            (1, (-2, 3, 0), (fixture.runners[2],), 1),
        ]
        for case in cases:
            with db.transaction(force_rollback=True):
                verify_scenario(db, motor, *case)
    print("SWL_PREMIOS_CREDITOS_JUEGOS_NUEVOS_OK")


if __name__ == "__main__":
    main()
