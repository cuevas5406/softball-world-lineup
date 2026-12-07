"""PF-08 isolated contract with the archived challenge RPC."""
from pathlib import Path
import sys

import psycopg

root = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]), dbname="swl_players_isolated",
                     user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text)")
    source = (root.parent / "02_retos.sql").read_text()
    db.execute(source[source.index("create table public.swl_v56_challenges"):
                      source.index("create function public.swl_v56_act_challenge")], prepare=False)
    db.execute((root.parent / "69_pf_estadios/instalacion.sql").read_text(), prepare=False)
    db.execute((root / "instalacion.sql").read_text(), prepare=False)

    home = "10000000-0000-4000-8000-000000000001"
    manager = "10000000-0000-4000-8000-000000000002"
    outsider = "10000000-0000-4000-8000-000000000003"
    db.execute("INSERT INTO public.teams VALUES(%s,%s)", (home, manager))
    db.execute("INSERT INTO public.team_admins VALUES(%s,%s,'active')", (home, manager))

    def as_user(actor):
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (actor,))
        db.execute("SET ROLE authenticated")

    def denied(fn, state):
        try:
            fn()
        except psycopg.Error as error:
            assert error.sqlstate == state, error
        else:
            raise AssertionError("Operación indebidamente aceptada")

    as_user(manager)
    stadium = db.execute("""SELECT swl_pf_stadium_submit(%s,'Parque','Provincia',
        'Municipio','','Dirección',18.5,-69.8)""", (home,)).fetchone()[0]

    def send():
        return db.execute("""SELECT (swl_pf_send_challenge_at_stadium(
           %s,NULL,'Rival',now()+interval '1 day',%s)).id""", (home, stadium)).fetchone()[0]

    def review(approved):
        db.execute("SELECT swl_pf_review_stadium(%s,%s,'REV-TEST','https://example.invalid/park.png')",
                   (stadium, approved))

    denied(send, "22023")
    denied(lambda: review(True), "42501")
    db.execute("RESET ROLE")
    assert db.execute("SELECT count(*) FROM swl_v56_challenges").fetchone()[0] == 0
    db.execute("SET ROLE service_role")
    review(True)
    as_user(outsider)
    denied(send, "42501")
    as_user(manager)
    challenge = send()
    db.execute("RESET ROLE")
    game = db.execute("""INSERT INTO swl_live_games VALUES(gen_random_uuid(),'SCHEDULED')
        RETURNING id""").fetchone()[0]
    db.execute("UPDATE swl_v56_challenges SET game_id=%s WHERE id=%s", (game, challenge))
    as_user(outsider)
    assert db.execute("SELECT swl_pf_game_stadium(%s)", (game,)).fetchone()[0] is None
    db.execute("RESET ROLE")
    db.execute("UPDATE swl_v56_challenges SET status='ACCEPTED' WHERE id=%s", (challenge,))
    as_user(outsider)
    assert db.execute("SELECT swl_pf_game_stadium(%s)", (game,)).fetchone()[0] == {
        "name": "Parque", "address": "Dirección", "latitude": 18.5,
        "longitude": -69.8, "photo_url": "https://example.invalid/park.png",
    }
    db.execute("RESET ROLE")
    db.execute("SET ROLE service_role")
    review(False)
    as_user(outsider)
    assert db.execute("SELECT swl_pf_game_stadium(%s)", (game,)).fetchone()[0] is None
    db.execute("RESET ROLE")
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.pf_challenge_stadium").fetchone()[0] == 1
    assert db.execute("SELECT count(*) FROM swl_private.pf_stadium_review").fetchone()[0] == 2
    print("OK: reto atómico, revisión, foto aprobada, visibilidad por estado y reversión")
