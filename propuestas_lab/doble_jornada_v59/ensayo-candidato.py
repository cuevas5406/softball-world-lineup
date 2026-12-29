"""Candidate isolated test. NEVER target LAB or production. Not run yet.

Uses the archived challenge/stadium RPCs and a minimal game table. The notice
trigger is a spy, not the real delivery worker; concurrency and real motor
integration remain independent acceptance gates.
"""
from datetime import datetime, timedelta, timezone
from pathlib import Path
from uuid import UUID, uuid4
import sys
import psycopg

root = Path(__file__).resolve().parent
assert len(sys.argv) == 2, "Pass the isolated local PostgreSQL port"
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                     dbname="swl_players_isolated", user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    assert db.execute("SELECT current_database()='swl_players_isolated' AND inet_server_addr()='127.0.0.1'::inet").fetchone()[0]
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("""CREATE TABLE public.swl_live_games(
        id uuid PRIMARY KEY,status text NOT NULL,
        swl_finish_reason text,swl_cancel_requested_by uuid)""")
    source = (root.parent / "02_retos.sql").read_text()
    db.execute(source[source.index("create table public.swl_v56_challenges"):
                      source.index("create function public.swl_v56_act_challenge")], prepare=False)
    db.execute((root.parent / "69_pf_estadios/instalacion.sql").read_text(), prepare=False)
    db.execute((root.parent / "71_pf_estadio_partido/instalacion.sql").read_text(), prepare=False)
    db.execute("""CREATE TABLE public.test_schedule_changes(challenge uuid, scheduled_at timestamptz);
        CREATE FUNCTION public.test_schedule_spy() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
          INSERT INTO public.test_schedule_changes VALUES(NEW.id,NEW.scheduled_at);
          RETURN NEW;
        END $$;
        CREATE TRIGGER test_schedule_spy AFTER UPDATE ON public.swl_v56_challenges
          FOR EACH ROW WHEN (OLD.scheduled_at IS DISTINCT FROM NEW.scheduled_at)
          EXECUTE FUNCTION public.test_schedule_spy();""", prepare=False)
    db.execute((root / "instalacion-candidata.sql").read_text(), prepare=False)
    home, away, manager, rival, stranger = [uuid4() for _ in range(5)]
    db.execute("INSERT INTO public.teams VALUES(%s,%s),(%s,%s)", (home,manager,away,rival))
    db.execute("INSERT INTO public.team_admins VALUES(%s,%s,'active'),(%s,%s,'active')",
               (home,manager,away,rival))
    def as_user(actor):
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (str(actor),))
        db.execute("SET ROLE authenticated")
    def denied(fn, state=None):
        try:
            with db.transaction():
                fn()
        except psycopg.Error as e:
            if state is not None:
                assert e.sqlstate == state, e
        else:
            raise AssertionError("Unexpected success")
    def send(request, when):
        return db.execute("SELECT public.swl_v59_send_double_challenge(%s,%s,%s,%s,%s,NULL)",
                          (request,home,away,when,"Estadio")).fetchone()[0]
    first_time = datetime.now(timezone.utc) + timedelta(days=1)
    key = uuid4()
    as_user(stranger)
    denied(lambda: send(key,first_time), "42501")
    as_user(manager)
    # Roll back all generated challenge identities before the destructive-free reversal.
    with db.transaction(force_rollback=True):
        pair = send(key,first_time)
        assert pair == send(key,first_time)
        denied(lambda: send(key,first_time + timedelta(days=1)), "22023")
        db.execute("RESET ROLE")
        ids = [UUID(pair["first"]),UUID(pair["second"])]
        rows = db.execute("""SELECT swl_double_number,scheduled_at FROM public.swl_v56_challenges
          WHERE swl_double_id=%s ORDER BY swl_double_number""",(key,)).fetchall()
        assert rows == [(1,first_time),(2,first_time + timedelta(hours=3))]
        # Fail second insert against an existing third-hour slot. First must roll back.
        as_user(manager)
        conflict_time = first_time + timedelta(days=2)
        db.execute("SELECT public.swl_v56_send_challenge(%s,%s,NULL,%s,%s)",
                   (home,away,conflict_time+timedelta(hours=3),"Estadio"))
        denied(lambda: send(uuid4(),conflict_time))
        db.execute("RESET ROLE")
        assert db.execute("SELECT count(*) FROM public.swl_v56_challenges WHERE scheduled_at=%s",
                          (conflict_time,)).fetchone()[0] == 0
        g1,g2 = uuid4(),uuid4()
        db.execute("INSERT INTO public.swl_live_games VALUES(%s,'IN_PROGRESS',NULL,NULL),(%s,'SCHEDULED',NULL,NULL)",
                   (g1,g2))
        db.execute("UPDATE public.swl_v56_challenges SET status='ACCEPTED',game_id=%s WHERE id=%s",(g1,ids[0]))
        db.execute("UPDATE public.swl_v56_challenges SET status='ACCEPTED',game_id=%s WHERE id=%s",(g2,ids[1]))
        denied(lambda: db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(g2,)))
        db.execute("UPDATE public.swl_live_games SET status='FINAL',swl_finish_reason='Knockout' WHERE id=%s",(g1,))
        assert db.execute("SELECT scheduled_at<=now() FROM public.swl_v56_challenges WHERE id=%s",(ids[1],)).fetchone()[0]
        db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(g1,))
        assert db.execute("SELECT count(*) FROM public.test_schedule_changes WHERE challenge=%s",(ids[1],)).fetchone()[0] == 1
        db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(g2,))
        assert db.execute('SELECT count(*) FROM swl_private.v59_double_request').fetchone()[0] == 1
        # Synthetic cleanup avoids an artificial common now() in this rollback transaction.
        db.execute("UPDATE public.swl_v56_challenges SET status='CANCELLED' WHERE id=%s",(ids[1],))
        # Each scenario uses an independent future slot; no sample affects the others.
        def scenario(offset, reason, second_status="ACCEPTED", pending_cancel=False,
                     late_accept=False):
            when = first_time + timedelta(days=offset)
            as_user(manager)
            result = send(uuid4(), when)
            db.execute("RESET ROLE")
            a,b = UUID(result["first"]),UUID(result["second"])
            x,y = uuid4(),uuid4()
            db.execute("INSERT INTO public.swl_live_games VALUES(%s,'IN_PROGRESS',NULL,NULL),(%s,'SCHEDULED',NULL,%s)",
                       (x,y,manager if pending_cancel else None))
            db.execute("UPDATE public.swl_v56_challenges SET status='ACCEPTED',game_id=%s WHERE id=%s",(x,a))
            db.execute("UPDATE public.swl_v56_challenges SET status=%s,game_id=%s WHERE id=%s",
                       (second_status,y,b))
            db.execute("UPDATE public.swl_live_games SET status='FINAL',swl_finish_reason=%s WHERE id=%s",(reason,x))
            def read():
                return db.execute("""SELECT scheduled_at,(SELECT count(*) FROM public.test_schedule_changes
                   WHERE challenge=%s) FROM public.swl_v56_challenges WHERE id=%s""",(b,b)).fetchone()
            advanced = reason in ("Knockout","Súper knockout") and second_status=="ACCEPTED" and not pending_cancel
            at,count = read()
            if advanced:
                assert at < when and count == 1
            else:
                assert at == when+timedelta(hours=3) and count == 0
            if late_accept:
                db.execute("UPDATE public.swl_v56_challenges SET status='ACCEPTED' WHERE id=%s",(b,))
                at,count = read()
                assert at < when and count == 1
            db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(x,))
            assert read() == (at,count)
            db.execute("UPDATE public.swl_v56_challenges SET status='CANCELLED' WHERE id=%s",(b,))
        scenario(4,"Súper knockout")
        scenario(5,"Reglamentario")
        scenario(6,"Knockout",second_status="CANCELLED")
        scenario(7,"Knockout",pending_cancel=True)
        scenario(8,"Súper knockout",second_status="SENT",late_accept=True)
        print("SWL_DOUBLE_EDGE_CASES_OK")
    db.execute("RESET ROLE")
    db.execute((root / "reversion-candidata.sql").read_text(),prepare=False)
    assert db.execute("SELECT to_regprocedure('public.swl_v59_send_double_challenge(uuid,uuid,uuid,timestamptz,text,uuid)')").fetchone()[0] is None
    print("SWL_DOUBLE_CANDIDATE_ISOLATED_OK")
