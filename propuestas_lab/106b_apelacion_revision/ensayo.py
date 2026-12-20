"""PF106-B candidate harness. No execution without separate authorization.
Loopback PostgreSQL 17.11 empty database only, reuses archived synthetic engine.
"""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys

folder=Path(__file__).resolve().parent
root=folder.parent
a106=root/"106_apelacion_planificador"
hashes={
 "instalacion.sql":"f89eeb8d06d5e9b3545f5f99ab0b8507b330f6a5c517efdcca957843ea880987",
 "reversion.sql":"c03b57f52296a7986115806fdc4d2e4ae65e9097b8861fab1a7b6bbb74852e5d",
}
def verify():
    for f,h in hashes.items():
        assert sha256((folder/f).read_bytes()).hexdigest()==h,f
    assert sha256((a106/"instalacion.sql").read_bytes()).hexdigest()=="a492fb266a4da40ff2bbcb0d91942e2e8bda0314ceb15168c0c841f2b96ab6e4"
    assert sha256((a106/"ensayo.py").read_bytes()).hexdigest()=="ee1e6fafd8425b16b805b49a4e70e8a4cee9a602f7f86d9b32a6f2c7796b5980"
    print("PF106B_IMMUTABLE_SHA256_OK")

def load_prior():
    spec=importlib.util.spec_from_file_location("pf106a",a106/"ensayo.py")
    mod=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    mod.verify_files()
    return mod

apply_call="SELECT swl_private.pf106_apply_fourth_out(%s,%s,%s,%s,%s,%s,%s)"
undo_call="SELECT swl_private.pf106_undo_fourth_out(%s,%s)"
signatures=[
 "swl_private.pf106_score_from_prior(public.swl_live_games,integer)",
 "swl_private.pf106_effective_payload(public.swl_game_events,bigint)",
 "swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)",
 "swl_private.pf106_undo_fourth_out(uuid,bigint)",
]
def exercise(db,p105):
    p104=p105.prior; pf,base,fixture,projection=p105.pf,p105.base,p105.fixture,p105.projection
    game=p105.game
    def args(source=2,base_no=2,kind="EARLY_RETOUCH",version=1,window=True,review=True):
        return (game,version,source,base_no,kind,window,review)
    def apply(**kw): return base.scalar(db,apply_call,args(**kw))
    def raw(version=1):
        return base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=%s",(game,version))
    def official():
        db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(game,))
        values={str(r[0]):r[1:] for r in db.execute("SELECT player_id,ab,h,rbi,sf,r FROM swl_private.game_batting(%s,NULL)",(game,))}
        db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
        return values
    def source57():
        return base.scalar(db,"SELECT public.swl_v57_spectator_box_source(%s)",(game,))
    def pitch():
        return base.scalar(db,"SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY version),'[]') FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))
    def batting_turn():
        return base.scalar(db,"SELECT jsonb_agg(to_jsonb(t) ORDER BY team_id) FROM public.swl_game_batting_turns t WHERE game_id=%s",(game,))
    with db.transaction(force_rollback=True):
        p104.seed(db,1,3)
        db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
        assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
        original,board,pitches,turn=raw(),base.board(db),pitch(),batting_turn()
        assert board[9]==2 and board[3]==0
        before=p104.snapshot(db)
        base.reject(db,"PF106B_REVIEW_REQUIRED",apply_call,args(review=False))
        base.reject(db,"PF106B_CLASSIFICATION_REVIEW_REQUIRED",apply_call,args(source=3,base_no=3))
        base.reject(db,"PF106_INPUT_OR_WINDOW",apply_call,args(window=False))
        base.actor(db,base.opponent)
        base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args())
        base.actor(db,p105.manager)
        assert p104.snapshot(db)==before
        revision=apply()
        assert revision["version"]==2
        assert raw()==original and raw(2)["event_type"]=="BASE_APPEAL"
        after=base.board(db)
        assert after[9]==1 and after[11]==[1]
        assert after[:8]==board[:8] and after[12:]==board[12:]
        assert pitch()==pitches and batting_turn()==turn
        for src in (projection.source(db),source57()):
            events=src["events"]
            assert len(events)==2 and events[0]["event_data"]["runs"]==1
            assert events[0]["event_data"]["rbi"]==1 and events[0]["event_data"]["scoring_player_ids"]==[fixture.runners[2]]
            assert events[1]["event_type"]=="BASE_APPEAL" and "batter_id" not in events[1]["event_data"]
        assert projection.batting(db)[p105.batter]["plate_appearances"]==1
        rows=official()
        assert rows[p105.batter]==(0,0,1,1,0)
        assert rows[fixture.runners[2]][-1]==1 and fixture.runners[1] not in rows
        base.reject(db,"PF106B_STALE",apply_call,args())
        base.actor(db,base.opponent)
        base.reject(db,"PF106B_UNDO_NOT_ALLOWED",undo_call,(game,2))
        base.actor(db,p105.manager)
        assert base.scalar(db,undo_call,(game,2))["version"]==3
        assert raw()==original and raw(3)["event_type"]=="UNDO_APPEAL"
        assert base.board(db)==board and pitch()==pitches and batting_turn()==turn
        for src in (projection.source(db),source57()):
            assert src["events"][0]["event_data"]["runs"]==2
            assert src["events"][0]["event_data"]["rbi"]==2
        rows=official()
        assert rows[p105.batter]==(0,0,2,1,0) and rows[fixture.runners[1]][-1]==1
        base.reject(db,"PF106B_UNDO_NOT_APPEAL",undo_call,(game,3))
        guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
        base.reject(db,"PF106B_HISTORICAL_EVENTS_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
        print("PF106B_FLY_SCORE_PROJECTIONS_AUDIT_UNDO_OK")
    with db.transaction(force_rollback=True):
        p104.seed(db,2,3)
        db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
        d=p104.payload(1,{"0":1,"2":4,"3":4},[pf.retirement(1,3,"TAG")],rbi=[3],before=[2,3])
        assert p104.call(db,d,p104.credit(po=1))["version"]==1
        original=raw(); pitches=pitch()
        assert apply(source=2,base_no=3,kind="MISSED_BASE")["version"]==2
        assert raw()==original and pitch()==pitches
        row=projection.source(db)["events"][0]["event_data"]
        assert (row["runs"],row["rbi"],row["batter_base"])==(1,1,1)
        assert row["scoring_player_ids"]==[fixture.runners[2]] and row["rbi_sources"]==[3]
        assert sum(x["putouts"] for x in row["fielding_credits"])==1
        assert official()[p105.batter][:4]==(1,1,1,0)
        print("PF106B_MIXED_HIT_RBI_PITCH_DEFENSE_UNCHANGED_OK")
    with db.transaction(force_rollback=True):
        p104.seed(db,1,3)
        assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=1,sf=True,before=[2,3]))["version"]==1
        db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=true WHERE id=%s",(game,))
        base.reject(db,"PF106B_CL_REVIEW_REQUIRED",apply_call,args())
        db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
        baseline=p104.snapshot(db)
        base.reject(db,"PF106B_RBI_REVIEW_REQUIRED",apply_call,args())
        assert p104.snapshot(db)==baseline
        print("PF106B_CL_AND_UNKNOWN_RBI_FAIL_CLOSED_OK")

def main():
    verify()
    if sys.argv[1:]==["--verify-only"]: return
    if len(sys.argv)!=2 or not sys.argv[1].isdigit() or not 1<=int(sys.argv[1])<=65535:
        raise SystemExit("usage: ensayo.py PORT or --verify-only")
    p106=load_prior(); p105=p106.import_fixture(); p104=p105.prior; pf,base=p105.pf,p105.base
    def ddl(db,name): db.execute((folder/name).read_text(),prepare=False)
    with base.connect("pf106b_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        pf.load(db); db.execute(pf.functions["game_pitching"]["definition"])
        p104.p.install(db); p104.install(db); p105.apply(db,"instalacion.sql"); p106.apply(db,"instalacion.sql")
        original=p104.defs(db); before=p104.snapshot(db)
        ddl(db,"instalacion.sql")
        assert p104.snapshot(db)==before
        installed=p104.defs(db)
        assert all({k:v for k,v in a.items() if k!="prosrc"}=={k:v for k,v in installed[s].items() if k!="prosrc"} for s,a in original.items())
        for sig in signatures:
            for role in ("anon","authenticated","service_role"):
                assert base.scalar(db,"SELECT NOT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        exercise(db,p105)
        p105.test_cases(db)
        assert p104.snapshot(db)[0]==before[0]
        current=p104.snapshot(db)
        ddl(db,"reversion.sql")
        assert p104.defs(db)==original and p104.snapshot(db)==current
        assert all(base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,)) for sig in signatures)
        print("PF106B_ISOLATED_REVERSAL_OK")

if __name__=="__main__":main()
