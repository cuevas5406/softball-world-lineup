"""PF-20: solo PostgreSQL desechable, nunca LAB."""
from pathlib import Path
import sys
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
import psycopg

root = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                     dbname="swl_players_isolated", user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text)")
    source = (root.parent / "02_retos.sql").read_text()
    db.execute(source[source.index("create table public.swl_v56_challenges"):source.rindex("commit;")], prepare=False)
    db.execute((root / "candidata.sql").read_text(), prepare=False)
    def uid(n):
        return f"10000000-0000-4000-8000-{n:012d}"
    home, away, local, rival, stranger = map(uid, range(1, 6))
    for team, actor in [(home, local), (away, rival)]:
        db.execute("INSERT INTO teams VALUES(%s,%s)", (team, actor))
        db.execute("INSERT INTO team_admins VALUES(%s,%s,'active')", (team, actor))
    game = uid(10)
    db.execute("INSERT INTO swl_live_games VALUES(%s,'OFFICIAL')", (game,))
    challenge = db.execute("""INSERT INTO swl_v56_challenges(home_team_id,away_team_id,scheduled_at,status)
        VALUES(%s,%s,now()+interval '1 day','ACCEPTED') RETURNING id""", (home,away)).fetchone()[0]
    def as_user(actor):
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (actor,))
        db.execute("SET ROLE authenticated")
    def act(team, action="read", revision=None):
        return db.execute("SELECT swl_pf_challenge_cancel(%s,%s,%s,%s)",
                          (challenge,team,action,revision)).fetchone()[0]
    def denied(fn, state):
        try:
            fn()
        except psycopg.Error as error:
            assert error.sqlstate == state, error
        else:
            raise AssertionError("Operación indebidamente aceptada")
    as_user(stranger)
    denied(lambda: act(home), "42501")
    as_user(local)
    assert act(home)["available"]
    denied(lambda: db.execute("SELECT swl_v56_act_challenge(%s,'CANCEL')",(challenge,)), "42501")
    assert act(home,"request",0)["revision"] == 1
    denied(lambda: act(home,"request",0),"40001")
    denied(lambda: act(home,"accept",1),"42501")
    denied(lambda: db.execute("SELECT * FROM swl_private.pf_challenge_cancel"),"42501")
    db.execute("RESET ROLE")
    denied(lambda: db.execute("UPDATE swl_v56_challenges SET game_id=%s WHERE id=%s",(game,challenge)),"55000")
    as_user(rival)
    denied(lambda: act(away,"accept",0),"42501")
    assert act(away,"reject",1)["state"] == "REJECTED"
    as_user(local)
    assert act(home,"request",1)["revision"] == 2
    as_user(rival)
    assert act(away,"accept",2)["state"] == "ACCEPTED"
    denied(lambda: act(away,"accept",2),"55000")
    db.execute("RESET ROLE")
    assert db.execute("SELECT status,game_id FROM swl_v56_challenges WHERE id=%s",(challenge,)).fetchone() == ("CANCELLED",None)
    assert db.execute("SELECT count(*) FROM swl_private.pf_challenge_cancel_audit").fetchone()[0] == 4
    assert db.execute("SELECT status FROM swl_live_games WHERE id=%s",(game,)).fetchone()[0] == "OFFICIAL"
    # Two separate sessions race on the same challenge and revision.
    race = db.execute("""INSERT INTO swl_v56_challenges(home_team_id,away_team_id,scheduled_at,status)
        VALUES(%s,%s,now()+interval '2 days','ACCEPTED') RETURNING id""", (home,away)).fetchone()[0]
    def race_actions(actions):
        barrier = Barrier(2)
        def worker(item):
            actor, team, action, revision = item
            with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                                 dbname="swl_players_isolated", user="postgres", autocommit=True) as conn:
                conn.execute("SET statement_timeout='10s'")
                conn.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",(actor,))
                conn.execute("SET ROLE authenticated")
                barrier.wait(timeout=10)
                try:
                    result = conn.execute("SELECT swl_pf_challenge_cancel(%s,%s,%s,%s)",
                        (race,team,action,revision)).fetchone()[0]
                    return ("ok",result)
                except psycopg.Error as error:
                    return ("error",error.sqlstate)
        with ThreadPoolExecutor(max_workers=2) as pool:
            return list(pool.map(worker,actions))
    results = race_actions([(local,home,"request",0),(rival,away,"request",0)])
    assert sorted(x[0] for x in results) == ["error","ok"], results
    assert next(x[1] for x in results if x[0]=="error") == "40001", results
    winner = next(x[1] for x in results if x[0]=="ok")
    responder, responder_team = (rival,away) if winner["requester_team"] == home else (local,home)
    results = race_actions([(responder,responder_team,"accept",1),
                            (responder,responder_team,"reject",1)])
    assert sorted(x[0] for x in results) == ["error","ok"], results
    assert next(x[1] for x in results if x[0]=="error") in ("42501","55000"), results
    final = next(x[1] for x in results if x[0]=="ok")["state"]
    assert db.execute("SELECT status FROM swl_v56_challenges WHERE id=%s",(race,)).fetchone()[0] == (
        "CANCELLED" if final=="ACCEPTED" else "ACCEPTED")
    assert db.execute("SELECT count(*) FROM swl_private.pf_challenge_cancel_audit WHERE challenge_id=%s",(race,)).fetchone()[0] == 2
    print("PF20_CONCURRENT_DECISIONS_VERIFIED")
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.pf_challenge_cancel_audit").fetchone()[0] == 6
    assert db.execute("SELECT status FROM swl_v56_challenges WHERE id=%s",(challenge,)).fetchone()[0] == "CANCELLED"
    assert db.execute("SELECT to_regprocedure('public.swl_pf_challenge_cancel(uuid,uuid,text,bigint)')").fetchone()[0] is None
    print("PF20_ISOLATED_VERIFIED")
