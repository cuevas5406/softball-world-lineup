"""PF106-D private SF->AB candidate, requires authorization to execute.
PostgreSQL 17.11 loopback, empty synthetic database only.
"""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys

folder=Path(__file__).resolve().parent
b106=folder.parent/"106b_apelacion_revision"
spec=importlib.util.spec_from_file_location("pf106b",b106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean)"
apply_call="SELECT swl_private.pf106d_apply_sf_to_ab(%s,%s,%s,%s,%s,%s,%s,%s)"
hashes={
 "instalacion.sql":"cb4467771cbaa504e3f8c114c1625a9ff0344e07b5919b8d0cd7fe65df9b754f",
 "reversion.sql":"3dd86a1f5716488f096dfad19b96e53698132b58f09b4c70f82fd9bbeef16f01",
}
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((b106/"ensayo.py").read_bytes()).hexdigest()=="9b0e27e01a6a5e9f90f2f4cb947864241109978d92997eed3152fac9ad9f1ae7"
    prior.verify()
    if sys.argv[1:]==["--verify-only"]: return
    prior.main()
    p106=prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,fixture,projection=p105.pf,p105.base,p105.fixture,p105.projection
    game=p105.game
    with base.connect("pf106d_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((b106/"instalacion.sql").read_text(),prepare=False)
        before=p104.snapshot(db);defs=p104.defs(db)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        for role in ("anon","authenticated","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        def args(source=3,base_no=3,version=1,window=True,sf=True,other=True):
            return (game,version,source,base_no,"EARLY_RETOUCH",window,sf,other)
        def raw():
            return base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
        def pitch():
            return base.scalar(db,"SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY version),'[]') FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))
        def turns():
            return base.scalar(db,"SELECT jsonb_agg(to_jsonb(t) ORDER BY team_id) FROM public.swl_game_batting_turns t WHERE game_id=%s",(game,))
        def official():
            db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(game,))
            rows={str(r[0]):r[1:] for r in db.execute("SELECT player_id,ab,h,rbi,sf,r FROM swl_private.game_batting(%s,NULL)",(game,))}
            db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
            return rows
        def sources():
            return (projection.source(db),base.scalar(db,"SELECT public.swl_v57_spectator_box_source(%s)",(game,)))
        with db.transaction(force_rollback=True):
            p104.seed(db,1,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
            assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
            original=raw();board=base.board(db);pitches=pitch();turn=turns()
            fielding=projection.source(db)["events"][0]["event_data"]["fielding_credits"]
            baseline=p104.snapshot(db)
            base.reject(db,"PF106D_REVIEW_REQUIRED",apply_call,args(sf=False))
            base.reject(db,"PF106D_REVIEW_REQUIRED",apply_call,args(other=False))
            base.reject(db,"PF106D_NOT_FULL_SF_REVERSAL",apply_call,args(source=2,base_no=2))
            base.reject(db,"PF106_INPUT_OR_WINDOW",apply_call,args(window=False))
            base.reject(db,"PF106B_STALE",apply_call,args(version=0))
            base.reject(db,"PF106B_CLASSIFICATION_REVIEW_REQUIRED",prior.apply_call,(game,1,3,3,"EARLY_RETOUCH",True,True))
            base.actor(db,base.opponent)
            base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args())
            base.actor(db,p105.manager)
            assert p104.snapshot(db)==baseline
            assert base.scalar(db,apply_call,args())["version"]==2
            assert raw()==original and pitch()==pitches and turns()==turn
            after=base.board(db)
            assert after[9]==0 and after[:8]==board[:8] and after[12:]==board[12:]
            for src in sources():
                events=src["events"]
                d=events[0]["event_data"]
                assert (d["runs"],d["rbi"],d["ab"],d["sf"])==(0,0,1,0)
                assert d["scoring_player_ids"]==[]
                assert len(events)==2 and events[1]["event_type"]=="BASE_APPEAL"
            assert projection.source(db)["events"][0]["event_data"]["fielding_credits"]==fielding
            assert projection.batting(db)[p105.batter]["plate_appearances"]==1
            rows=official()
            assert rows[p105.batter]==(1,0,0,0,0)
            assert rows.get(fixture.runners[1],(0,0,0,0,0))[-1]==0
            assert rows.get(fixture.runners[2],(0,0,0,0,0))[-1]==0
            base.reject(db,"PF106B_STALE",apply_call,args())
            assert base.scalar(db,prior.undo_call,(game,2))["version"]==3
            assert raw()==original and base.board(db)==board and pitch()==pitches and turns()==turn
            for src in sources():
                d=src["events"][0]["event_data"]
                assert (d["runs"],d["rbi"],d["ab"],d["sf"])==(2,2,0,1)
            assert official()[p105.batter]==(0,0,2,1,0)
            guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
            base.reject(db,"PF106D_HISTORICAL_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
        with db.transaction(force_rollback=True):
            p104.seed(db,1,3)
            assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=true WHERE id=%s",(game,))
            baseline=p104.snapshot(db)
            base.reject(db,"PF106B_CL_REVIEW_REQUIRED",apply_call,args())
            assert p104.snapshot(db)==baseline
        print("PF106D_SF_AB_PROJECTIONS_UNDO_REJECTIONS_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.defs(db)==defs and p104.snapshot(db)==current
        assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,))
        print("PF106D_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
