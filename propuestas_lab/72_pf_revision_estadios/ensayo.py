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
    db.execute((root.parent / "71_pf_estadio_partido/instalacion.sql").read_text(), prepare=False)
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

    db.execute("INSERT INTO auth.users(id,email) VALUES(%s,'review@example.invalid')", (outsider,))
    db.execute("INSERT INTO swl_private.pf_stadium_reviewer VALUES(%s)", (outsider,))
    png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jU1sAAAAASUVORK5CYII="
    def submit(image):
        return db.execute("""SELECT swl_pf_stadium_submit_with_photo(
            %s,'Estadio','Provincia','Municipio','','Dirección',18.5,-69.9,%s)""",
            (home,image)).fetchone()[0]
    as_user(manager)
    denied(lambda: submit("AAAA"), "22023")
    stadium = submit(png)
    denied(lambda: db.execute("SELECT swl_pf_stadium_review_queue()"), "42501")
    assert db.execute("SELECT swl_pf_stadium_picture(%s)", (stadium,)).fetchone()[0] is None

    as_user(outsider)
    assert db.execute("SELECT id FROM swl_pf_stadium_review_queue()").fetchone()[0] == stadium
    assert db.execute("SELECT swl_pf_stadium_picture(%s)", (stadium,)).fetchone()[0].replace("\n", "") == png
    db.execute("SELECT swl_pf_stadium_review_decision(%s,true)", (stadium,))
    as_user(manager)
    assert db.execute("SELECT swl_pf_stadium_picture(%s)", (stadium,)).fetchone()[0].replace("\n", "") == png
    denied(lambda: db.execute("SELECT swl_pf_stadium_review_decision(%s,false)", (stadium,)), "42501")
    as_user(outsider)
    db.execute("SELECT swl_pf_stadium_review_decision(%s,false)", (stadium,))
    as_user(manager)
    assert db.execute("SELECT swl_pf_stadium_picture(%s)", (stadium,)).fetchone()[0] is None
    db.execute("RESET ROLE")
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.pf_stadium_picture").fetchone()[0] == 1
    assert db.execute("SELECT count(*) FROM swl_private.pf_stadium_review").fetchone()[0] == 2
    print("OK foto privada, aprobación auditada, roles, revocación y reversión")
