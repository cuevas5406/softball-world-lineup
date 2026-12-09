"""PF-20: fixture local desechable PostgreSQL 17.11. No usar LAB.
El emisor de avisos es un doble de prueba, no valida FCM ni permisos reales.
"""
from pathlib import Path
import sys
import psycopg

root = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                     dbname="swl_players_isolated", user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text)")
    source = (root.parent / "02_retos.sql").read_text()
    db.execute(source[source.index("create table public.swl_v56_challenges"):
                      source.index("revoke all on function public.swl_v56_send_challenge")], prepare=False)
    db.execute("""
      CREATE TABLE swl_private.v59_notice_inbox(
        challenge_id uuid,event_key text,kind text,invalidated_at timestamptz,
        target uuid, UNIQUE(challenge_id,event_key));
      CREATE FUNCTION swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid)
        RETURNS void LANGUAGE sql AS $$
        INSERT INTO swl_private.v59_notice_inbox(challenge_id,event_key,kind,target)
          VALUES($8,$1,$2,$10) ON CONFLICT DO NOTHING
        $$;
    """, prepare=False)
    db.execute((root / "cancelacion-reto-aceptado.sql").read_text(), prepare=False)
    home, away, manager, rival, outsider = [
        f"10000000-0000-4000-8000-{i:012d}" for i in range(1,6)]
    for team, user in [(home,manager),(away,rival)]:
        db.execute("INSERT INTO public.teams VALUES(%s,%s)",(team,user))
        db.execute("INSERT INTO public.team_admins VALUES(%s,%s,'active')",(team,user))
    def actor(user):
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",(user,))
        db.execute("SET ROLE authenticated")
    def deny(fn, state):
        try:
            fn()
        except psycopg.Error as error:
            assert error.sqlstate == state, error
        else:
            raise AssertionError("Operación indebidamente aceptada")
    def new_challenge():
        db.execute("RESET ROLE")
        return db.execute("""INSERT INTO public.swl_v56_challenges
            (home_team_id,away_team_id,scheduled_at,status)
            VALUES(%s,%s,clock_timestamp()+interval '1 day','ACCEPTED') RETURNING id""",
            (home,away)).fetchone()[0]
    def act(c,team,action,request=None):
        return db.execute("SELECT public.swl_pf20_challenge_cancel(%s,%s,%s,%s)",
                          (c,team,action,request)).fetchone()[0]
    c = new_challenge()
    actor(outsider)
    deny(lambda: act(c,home,"read"),"42501")
    actor(manager)
    assert act(c,home,"read") is None
    deny(lambda: db.execute("SELECT public.swl_v56_act_challenge(%s,'CANCEL')",(c,)),"42501")
    req = act(c,home,"request")
    assert req["decision"] == "PENDING"
    assert act(c,home,"request") == req
    deny(lambda: act(c,home,"approve",req["request_id"]),"42501")
    actor(rival)
    assert act(c,away,"read") == req
    assert act(c,away,"reject",req["request_id"])["decision"] == "REJECTED"
    actor(manager)
    req2 = act(c,home,"request")
    actor(rival)
    deny(lambda: act(c,away,"approve",req["request_id"]),"42501")
    assert act(c,away,"approve",req2["request_id"])["decision"] == "APPROVED"
    db.execute("RESET ROLE")
    assert db.execute("SELECT status FROM public.swl_v56_challenges WHERE id=%s",(c,)).fetchone()[0] == "CANCELLED"
    assert db.execute("SELECT count(*) FROM swl_private.v59_notice_inbox WHERE challenge_id=%s AND event_key LIKE '%%:pf20:request' AND invalidated_at IS NULL",(c,)).fetchone()[0] == 0
    c2 = new_challenge()
    actor(manager)
    req3 = act(c2,home,"request")
    db.execute("RESET ROLE")
    db.execute("UPDATE public.swl_v56_challenges SET scheduled_at=scheduled_at+interval '1 hour' WHERE id=%s",(c2,))
    actor(rival)
    deny(lambda: act(c2,away,"approve",req3["request_id"]),"42501")
    actor(manager)
    req4 = act(c2,home,"request")
    db.execute("RESET ROLE")
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT decision FROM swl_private.pf20_cancel_request WHERE id=%s",(req4["request_id"],)).fetchone()[0] == "INVALIDATED"
    assert db.execute("SELECT count(*) FROM swl_private.pf20_cancel_request").fetchone()[0] == 4
    assert db.execute("SELECT status FROM public.swl_v56_challenges WHERE id=%s",(c,)).fetchone()[0] == "CANCELLED"
    print("OK PF-20: permisos, doble aprobación, rechazo, caducidad por cambio, avisos simulados y reversión")
