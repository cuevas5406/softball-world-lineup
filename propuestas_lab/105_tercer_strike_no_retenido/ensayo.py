"""PF105 candidate; run only after explicit isolated authorization.
Reuses the PF104 synthetic loopback fixture. Never connect to LAB.
"""
from pathlib import Path
import importlib.util
import psycopg
from psycopg.types.json import Jsonb

folder=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("pf104",folder.parent/"104_motor_batazos_mixtos"/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
pf,base,fixture,projection=prior.pf,prior.base,prior.fixture,prior.projection
game,manager,batter=prior.game,prior.manager,prior.batter
record="SELECT public.swl_v59_record_fielding_play(%s,%s,'DROPPED_THIRD_STRIKE',%s,%s,%s)"
def payload(safe,retired=(),cause="WILD_PITCH",before=None):
    d=dict(safe_destinations=safe,retirements=list(retired),advance_cause=cause)
    if before is not None: d["runs_before_final_out"]=before
    return d
def call(db,d,c=(),version=0):
    return base.scalar(db,record,(game,version,batter,Jsonb(d),Jsonb(list(c))))
def reject(db,error,d,c=(),version=0,bid=batter):
    base.reject(db,error,record,(game,version,bid,Jsonb(d),Jsonb(list(c))))
def seed(db,outs,occ,strikes=2):
    prior.seed(db,outs,occ)
    db.execute("UPDATE public.swl_live_games SET strikes=%s WHERE id=%s",(strikes,game))
    return base.board(db)
def apply(db,name):
    db.execute((folder/name).read_text(),prepare=False)
def test_cases(db):
    cases=[
       ("safe_wp",0,0,payload({"0":1}),[],0,0),
       ("safe_pb",0,0,payload({"0":1},cause="PASSED_BALL"),[],0,0),
       ("loaded_two_outs",2,3,payload({"0":1,"1":2,"2":3,"3":4}),[],0,1),
       ("third_before_first",2,3,payload({"1":2,"2":3,"3":4},[pf.b0]),prior.credit(po=1),1,0),
       ("third_force",2,3,payload({"0":1,"2":3,"3":4},[pf.f1]),prior.credit(po=1),1,0),
       ("third_time",2,3,payload({"0":1,"2":2,"3":4},[pf.retirement(1,3,"TAG")],before=[3]),prior.credit(po=1),1,1),
    ]
    for label,outs,occ,d,c,n,runs in cases:
        with db.transaction(force_rollback=True):
            board=seed(db,outs,occ)
            identity=fixture.state(db)
            db.execute("SET LOCAL ROLE authenticated")
            assert call(db,d,c)["version"]==1
            db.execute("RESET ROLE")
            event=base.scalar(db,"SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=1",(game,))
            assert event["play_kind"]=="DROPPED_THIRD_STRIKE"
            assert (event["outs_added"],event["runs"],event["rbi"],event["ab"])==(n,runs,0,1)
            assert event["advance_cause"]==d["advance_cause"]
            assert base.scalar(db,"SELECT jsonb_build_array(outs,hits,walks,strikes_out) FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1",(game,))==[n,0,0,1]
            b=projection.batting(db)[batter]
            assert (b["plate_appearances"],b["at_bats"],b["hits"],b["strikeouts"])==(1,1,0,1),b
            source=projection.source(db)["events"][0]["event_data"]
            assert source["play_kind"]==event["play_kind"] and source["advance_cause"]==d["advance_cause"]
            prior.p.set_official(db)
            assert base.scalar(db,"SELECT jsonb_build_array(ab,h,rbi,k) FROM swl_private.game_batting(%s,%s)",(game,batter))==[1,0,0,1]
            assert base.scalar(db,"SELECT jsonb_build_array(outs,h,bb,k) FROM swl_private.game_pitching(%s,NULL)",(game,))==[n,0,0,1]
            db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
            db.execute("SET LOCAL ROLE authenticated")
            assert base.scalar(db,prior.undo,(game,1))["version"]==2
            db.execute("RESET ROLE")
            assert base.board(db)==board and fixture.state(db)==identity
            assert projection.batting(db)=={} and projection.source(db)["pitches"]==[]
            print("PF105_CASE_OK",label)
def invalid(db):
    with db.transaction(force_rollback=True):
        board=seed(db,0,1)
        reject(db,"PF105_DROPPED_STRIKE_CLASSIFICATION",payload({"0":1,"1":2}))
        assert base.board(db)==board
    with db.transaction(force_rollback=True):
        board=seed(db,0,0,strikes=1)
        reject(db,"PF105_DROPPED_STRIKE_CLASSIFICATION",payload({"0":1}))
        assert base.board(db)==board
    with db.transaction(force_rollback=True):
        board=seed(db,0,0)
        d=payload({"0":1})
        reject(db,"SWL_V59_FIELDING_INVALID",dict(d,dropped=True))
        reject(db,"PF105_DROPPED_STRIKE_PAYLOAD",dict(d,rbi=1))
        reject(db,"PF105_DROPPED_STRIKE_CLASSIFICATION",dict(d,advance_cause="STEAL"))
        reject(db,"SWL_V59_FIELDING_TOTAL",d,prior.credit(err=1))
        reject(db,"SWL_V59_FIELDING_EVENT_MISMATCH",d,prior.credit(po=1))
        reject(db,"PF103_WRONG_BATTER",d,bid=fixture.runners[0])
        reject(db,"El partido o la versión cambió antes de anotar.",d,version=1)
        base.actor(db,base.opponent)
        reject(db,"Solo anota el mánager del equipo al bate.",d)
        assert base.board(db)==board
    print("PF105_INVALID_ATOMIC_OK")
def main():
    with base.connect("pf105_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        pf.load(db)
        db.execute(pf.functions["game_pitching"]["definition"])
        prior.p.install(db)
        prior.install(db)
        original=prior.defs(db); rows=prior.snapshot(db)
        apply(db,"instalacion.sql")
        assert prior.snapshot(db)==rows
        installed=prior.defs(db)
        assert all({k:v for k,v in a.items() if k!="prosrc"}=={k:v for k,v in installed[s].items() if k!="prosrc"} for s,a in original.items())
        assert base.scalar(db,"SELECT NOT has_function_privilege('anon','public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('authenticated','swl_private.pf103_record(uuid,bigint,uuid,jsonb)','EXECUTE')")
        test_cases(db)
        invalid(db)
        prior.test_cases(db)
        rows=prior.snapshot(db)
        apply(db,"reversion.sql")
        assert prior.defs(db)==original and prior.snapshot(db)==rows
        apply(db,"instalacion.sql")
        seed(db,0,0)
        assert call(db,payload({"0":1}))["version"]==1
        for undone in (False,True):
            if undone: assert base.scalar(db,prior.undo,(game,1))["version"]==2
            try:
                apply(db,"reversion.sql")
            except psycopg.Error as ex:
                db.execute("ROLLBACK")
                assert ex.diag.message_primary=="PF105_HISTORICAL_EVENTS_REVERSION_BLOCKED"
            else: raise AssertionError("Unsafe historical reversal")
        print("PF105_ISOLATED_OK")
if __name__=="__main__":
    main()
