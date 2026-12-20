"""PF106-B supplemental concurrency harness. NOT executed by publication.
Requires separate authorization for this file together with immutable 106-B.
Run python ensayo_concurrencia.py PORT against a disposable empty 17.11 loopback database.
"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import time

folder=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("pf106b",folder/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)

def race(db,base,app,fn,op,expected):
    def rival():
        with base.connect(app) as other:
            base.actor(other,fn)
            base.reject(other,expected,op[0],op[1])
    # Outer executor permits the primary transaction to exit even if an
    # assertion fails, so the contender cannot strand a lock.
    with ThreadPoolExecutor(max_workers=1) as pool:
        with db.transaction():
            answer=base.scalar(db,op[0],op[1])
            future=pool.submit(rival)
            for _ in range(100):
                db.execute("SELECT pg_stat_clear_snapshot()")
                if base.scalar(db,"SELECT EXISTS(SELECT FROM pg_stat_activity WHERE application_name=%s AND wait_event_type='Lock')",(app,)):
                    break
                time.sleep(.04)
            else: raise AssertionError("PF106B race did not observe blocking")
        future.result(timeout=10)
        return answer

def main():
    # Existing isolated suite validates installation/reversal and leaves
    # all dependencies installed; then exercise new races on a fresh fixture.
    prior.main()
    p106=prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior; pf,base,fixture=p105.pf,p105.base,p105.fixture
    game=p105.game
    with base.connect("pf106b_race_primary") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        p104.seed(db,1,3)
        db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
        assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
        original=base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
        board=base.board(db)
        pitchers=base.scalar(db,"SELECT jsonb_agg(to_jsonb(p) ORDER BY version) FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))
        turns=base.scalar(db,"SELECT jsonb_agg(to_jsonb(t) ORDER BY team_id) FROM public.swl_game_batting_turns t WHERE game_id=%s",(game,))
        op=(prior.apply_call,(game,1,2,2,"EARLY_RETOUCH",True,True))
        assert race(db,base,"pf106b_apply_rival",p105.manager,op,"PF106B_STALE")["version"]==2
        assert base.board(db)[9]==1
        assert base.scalar(db,"SELECT count(*) FROM public.swl_game_events WHERE game_id=%s AND event_type='BASE_APPEAL'",(game,))==1
        assert race(db,base,"pf106b_undo_rival",p105.manager,(prior.undo_call,(game,2)),"PF106B_UNDO_STALE")["version"]==3
        assert base.board(db)==board
        assert base.scalar(db,"SELECT count(*) FROM public.swl_game_events WHERE game_id=%s AND event_type='UNDO_APPEAL'",(game,))==1
        assert base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))==original
        assert base.scalar(db,"SELECT jsonb_agg(to_jsonb(p) ORDER BY version) FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))==pitchers
        assert base.scalar(db,"SELECT jsonb_agg(to_jsonb(t) ORDER BY team_id) FROM public.swl_game_batting_turns t WHERE game_id=%s",(game,))==turns
        print("PF106B_APPLY_UNDO_CONCURRENCY_ONE_EVENT_EACH_OK")
        import psycopg
        try:
            db.execute((folder/"reversion.sql").read_text(),prepare=False)
        except psycopg.Error as ex:
            db.execute("ROLLBACK")
            assert ex.diag.message_primary=="PF106B_HISTORICAL_EVENTS_REVERSION_BLOCKED"
        else: raise AssertionError("PF106B historical reversal was not blocked")
        print("PF106B_CONCURRENCY_HISTORY_GUARD_OK")

if __name__=="__main__": main()
