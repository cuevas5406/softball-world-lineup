"""PF-18 candidate regression. Fresh isolated PostgreSQL 17.11 only; never LAB."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from time import monotonic, sleep
import sys

import psycopg
from psycopg.types.json import Jsonb

root = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]), dbname="swl_players_isolated",
                     user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text)")
    source = (root.parent / "02_retos.sql").read_text()
    db.execute(source[source.index("create table public.swl_v56_challenges"):
                      source.index("create function public.swl_v56_act_challenge")], prepare=False)
    baseline = (root.parent / "58_v59_alineaciones/SWL-V59-Alineaciones-transaccion-LAB.sql").read_text()
    db.execute(baseline[baseline.index("CREATE FUNCTION swl_private.v59_lineup_template_snapshot"):
                        baseline.index("CREATE FUNCTION public.swl_v59_lineup_templates")], prepare=False)
    db.execute((root / "instalacion-candidata-concurrencia.sql").read_text(), prepare=False)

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

    away = "10000000-0000-4000-8000-000000000005"
    db.execute("INSERT INTO public.teams VALUES(%s,%s)",(away,outsider))
    db.execute("INSERT INTO public.team_admins VALUES(%s,%s,'active')",(away,outsider))
    players = [f"10000000-0000-4000-8000-{i:012d}" for i in range(10,19)]
    for player in players:
        db.execute("INSERT INTO players(id,first_name) VALUES(%s,'Prueba')",(player,))
        db.execute("INSERT INTO rosters VALUES(%s,%s,false,NULL)",(home,player))
    draft = {"selected": players, "positions": dict(zip(players,"P C 1B 2B 3B SS LF CF RF".split())),
             "pitcherBats": True}
    db.execute("ALTER TABLE public.teams ADD COLUMN name text DEFAULT 'Equipo'")
    as_user(manager)
    challenge = db.execute("""SELECT (swl_v56_send_challenge(%s,NULL,'Externo',
       now()+interval '1 day','Cancha')).id""",(home,)).fetchone()[0]
    saved = db.execute("SELECT swl_pf_external_lineup(%s,%s,NULL,%s)",
                       (home,challenge,Jsonb(draft))).fetchone()[0]
    assert saved["selected"] == players
    def act(action, team, code=None):
        return db.execute("SELECT swl_pf_external_challenge(%s,%s,%s,%s)",
                         (action,team,challenge,code)).fetchone()[0]
    code = act("invite",home)["code"]
    assert act("invite",home)["code"] == code
    as_user(outsider)
    denied(lambda: act("approve",away),"42501")
    denied(lambda: act("request",away,"SWL-INVALIDO"),"22023")
    assert act("request",away,code)["submitted"]
    denied(lambda: act("approve",away),"42501")
    assert db.execute("SELECT swl_pf_external_lineup(%s,%s)",(away,challenge)).fetchone()[0] is None
    as_user(manager)
    denied(lambda: act("approve",home),"22023")
    def repeat_request():
        with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                             dbname="swl_players_isolated", user="postgres",
                             application_name="swl_pf18_repeat", autocommit=True) as other:
            other.execute("SET statement_timeout='8s'")
            other.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (outsider,))
            other.execute("SET ROLE authenticated")
            denied(lambda: other.execute(
                "SELECT swl_pf_external_challenge('request',%s,%s,%s)",
                (away, challenge, code)), "22023")

    with ThreadPoolExecutor(max_workers=1) as pool:
        with db.transaction():
            db.execute("RESET ROLE")
            db.execute("SELECT id FROM public.swl_v56_challenges WHERE id=%s FOR UPDATE", (challenge,))
            repeat = pool.submit(repeat_request)
            deadline = monotonic() + 5
            while True:
                db.execute("SELECT pg_stat_clear_snapshot()")
                waiting = db.execute("""SELECT EXISTS (
                    SELECT FROM pg_stat_activity
                    WHERE application_name='swl_pf18_repeat' AND wait_event_type='Lock'
                )""").fetchone()[0]
                if waiting:
                    break
                assert monotonic() < deadline, "La solicitud no esperó el bloqueo del reto"
                sleep(.02)
            as_user(manager)
            assert act("reject",home,code)["rejected"]
        repeat.result(timeout=8)
    new_code = act("invite",home)["code"]
    assert new_code != code
    as_user(outsider)
    denied(lambda: act("request",away,code),"22023")
    assert act("request",away,new_code)["submitted"]
    as_user(manager)
    denied(lambda: act("approve",home,code),"22023")
    denied(lambda: act("reject",home,code),"22023")
    assert act("approve",home,new_code)["approved"]
    db.execute("RESET ROLE")
    assert db.execute("""SELECT status,away_team_id,stadium FROM swl_v56_challenges
       WHERE id=%s""",(challenge,)).fetchone() == ("SENT",__import__("uuid").UUID(away),"Cancha")
    game = db.execute("INSERT INTO swl_live_games VALUES(gen_random_uuid(),'SCHEDULED') RETURNING id").fetchone()[0]
    db.execute("UPDATE swl_v56_challenges SET status='ACCEPTED',game_id=%s WHERE id=%s",(game,challenge))
    as_user(manager)
    assert db.execute("SELECT swl_pf_external_lineup(%s,NULL,%s)",(home,game)).fetchone()[0] == saved
    db.execute("RESET ROLE")
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT prepared_lineup FROM swl_private.pf_external_invite").fetchone()[0] == saved
    print("OK código, solicitud concurrente durante rotación, aprobación, privacidad de alineación y conservación al vincular y revertir")
