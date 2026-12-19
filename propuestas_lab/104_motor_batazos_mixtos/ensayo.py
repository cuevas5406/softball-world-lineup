"""PF104 authorized isolated test. No connection except 127.0.0.1."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import time
import psycopg
from psycopg.types.json import Jsonb

folder=Path(__file__).resolve().parent
p103=folder.parent/"103_motor_jugadas_compuestas"
spec=importlib.util.spec_from_file_location("pf103",p103/"ensayo_ampliado.py")
p=importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)
pf,base,fixture,projection=p.pf,p.base,p.fixture,p.projection
game,manager,batter=pf.game,pf.manager,pf.batter
record="SELECT public.swl_v59_record_fielding_play(%s,%s,'MIXED_BATTED',%s,%s,%s)"
undo=pf.undo
signatures=[
"swl_private.pf103_record(uuid,bigint,uuid,jsonb)",
"swl_private.pf103_undo(public.swl_live_games,public.swl_game_events,uuid)",
"public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)",
"public.swl_v53_batting_stats(uuid)","swl_private.game_batting(uuid,uuid)",
"public.swl_v59_spectator_box_source(uuid)","public.swl_v57_spectator_box_source(uuid)",
"public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)"]
def defs(db):
    return {s:base.scalar(db,"SELECT to_jsonb(p) FROM pg_proc p WHERE oid=%s::regprocedure",(s,)) for s in signatures}
def snapshot(db):
    tables=("public.swl_live_games","public.swl_game_events","public.swl_game_lineups",
      "public.players","public.swl_game_batting_turns","public.swl_v56_runner_identity",
      "public.swl_v56_pitching_events","public.team_admins","swl_private.pf103_before",
      "swl_private.v59_fielding_event")
    return ({t:base.scalar(db,f"SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY to_jsonb(x)::text),'[]') FROM {t} x")
      for t in tables},db.execute("SELECT schemaname,sequencename,last_value FROM pg_sequences ORDER BY 1,2").fetchall())
def install(db):
    db.execute((folder/"instalacion.sql").read_text(),prepare=False)
def revert(db):
    db.execute((folder/"reversion.sql").read_text(),prepare=False)
def seed(db,outs,occupied):
    fixture.seed(db,outs,occupied)
    db.execute("UPDATE public.swl_live_games SET away_runs=0,away_innings='[0]' WHERE id=%s",(game,))
    return base.board(db)
def credit(po=0,err=0):
    return [dict(player_id=p.first_base,position="1B",putouts=po,assist=False,errors=err)]
def payload(hit,safe,retired=(),rbi=(),error_runs=(),before=None,force=False):
    d=dict(hit_bases=hit,safe_destinations=safe,retirements=list(retired),
       rbi=len(rbi),rbi_sources=list(rbi),error_only_run_sources=list(error_runs),
       would_force_out_without_error=force,sacrifice_fly=False,swl_fielding_reviewed=True)
    if before is not None: d["runs_before_final_out"]=before
    return d
def call(db,d,c,version=0,bid=batter):
    return base.scalar(db,record,(game,version,bid,Jsonb(d),Jsonb(c)))
def reject(db,expected,d,c,version=0,bid=batter):
    base.reject(db,expected,record,(game,version,bid,Jsonb(d),Jsonb(c)))
def test_cases(db):
    cases=[
      ("single_error",0,1,payload(1,{"0":2,"1":4},error_runs=[1]),credit(err=1),1,1,0,1,0),
      ("double_error",0,1,payload(2,{"0":3,"1":4},rbi=[1]),credit(err=1),1,1,0,1,1),
      ("hit_tag",0,1,payload(1,{"0":1},[pf.retirement(1,3,"TAG")]),credit(po=1),1,0,1,0,0),
      ("error_force",0,1,payload(0,{"0":1},[pf.f1],force=True),credit(po=1,err=1),0,1,1,0,0),
      ("third_force",2,3,payload(0,{"0":1,"2":3,"3":4},[pf.f1],force=True),credit(po=1,err=1),0,1,1,0,0),
      ("third_time",2,3,payload(1,{"0":1,"2":2,"3":4},[pf.retirement(1,3,"TAG")],rbi=[3],before=[3]),credit(po=1),1,0,1,1,1),
    ]
    for label,outs,occ,d,c,h,e,n,r,ce in cases:
        with db.transaction(force_rollback=True):
            board=seed(db,outs,occ)
            identity=fixture.state(db)
            db.execute("SET LOCAL ROLE authenticated")
            assert call(db,d,c)["version"]==1
            db.execute("RESET ROLE")
            state=base.board(db)
            assert (state[13],state[14],state[9])==(h,e,r),(label,state)
            assert state[3]==(outs+n)%3
            event=base.scalar(db,"SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=1",(game,))
            assert event["play_kind"]=="MIXED_BATTED"
            assert (event["batter_base"],event["errors_added"],event["outs_added"],event["runs"],event["rbi"])==(d["hit_bases"],e,n,r,ce),event
            assert base.scalar(db,"SELECT jsonb_build_array(outs,hits,walks,strikes_out) FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1",(game,))==[n,h,0,0]
            b=projection.batting(db)[batter]
            assert (b["plate_appearances"],b["at_bats"],b["hits"],b["doubles"])==(1,1,h,int(d["hit_bases"]==2)),b
            source=projection.source(db)
            row=source["events"][0]["event_data"]
            assert row["errors_added"]==e and row["batter_base"]==d["hit_bases"]
            assert sum(a["putouts"] for a in row["fielding_credits"])==n
            assert sum(a["errors"] for a in row["fielding_credits"])==e
            p.set_official(db)
            assert p.official_batting(db)[batter][:4]==(1,h,ce,0)
            assert base.scalar(db,"SELECT jsonb_build_array(outs,h,bb,k) FROM swl_private.game_pitching(%s,NULL)",(game,))==[n,h,0,0]
            db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
            base.actor(db,base.opponent)
            base.reject(db,"PF103_UNDO_NOT_ALLOWED",undo,(game,1))
            base.actor(db,manager)
            db.execute("SET LOCAL ROLE authenticated")
            assert base.scalar(db,undo,(game,1))["version"]==2
            db.execute("RESET ROLE")
            assert base.board(db)==board and fixture.state(db)==identity
            assert base.scalar(db,"SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s",(game,fixture.away))==1
            assert projection.batting(db)=={} and projection.source(db)["pitches"]==[]
            assert base.scalar(db,"SELECT count(*) FROM swl_private.v59_fielding_event f JOIN public.swl_game_events e ON e.id=f.event_id WHERE e.game_id=%s AND e.version=1",(game,))==1
            print("PF104_CASE_OK",label)
def invalid(db):
    with db.transaction(force_rollback=True):
        board=seed(db,0,1)
        d=payload(1,{"0":2,"1":4},error_runs=[1]); c=credit(err=1)
        reject(db,"PF103_WRONG_BATTER",d,c,bid=fixture.runners[0])
        reject(db,"El partido o la versión cambió antes de anotar.",d,c,version=2)
        reject(db,"SWL_V59_FIELDER_NOT_ACTIVE",d,[dict(c[0],player_id=batter)])
        reject(db,"SWL_V59_FIELDING_INVALID",dict(d,mixed=True),c)
        reject(db,"SWL_V59_FIELDING_INVALID",dict(d,errors_added=1),c)
        base.reject(db,"PF103_INVALID_PAYLOAD",pf.record,(game,0,batter,Jsonb(d),Jsonb([])))
        reject(db,"PF104_HIT_RETIREMENT",payload(1,{"0":1},[pf.f1]),credit(po=1))
        reject(db,"PF104_INVALID_CLASSIFICATION",dict(d,would_force_out_without_error=True),c)
        reject(db,"PF104_ERROR_RUN",dict(d,rbi=1,rbi_sources=[1]),c)
        reject(db,"PF104_RBI_COUNT",dict(d,rbi=1),c)
        reject(db,"PF103_DESTINATION_ORDER",dict(d,safe_destinations={"0":2,"1":2}),c)
        reject(db,"PF103_OUT_COUNT",payload(0,{},[pf.f1,pf.b0]),credit(po=1,err=1))
        base.actor(db,base.opponent)
        reject(db,"Solo anota el mánager del equipo al bate.",d,c)
        assert base.board(db)==board
        assert base.scalar(db,"SELECT count(*) FROM public.swl_game_events WHERE game_id=%s",(game,))==0
    print("PF104_INVALID_AUTH_ATOMIC_OK")
def concurrency(db):
    board=seed(db,0,1);d=payload(1,{"0":2,"1":4},error_runs=[1]);c=credit(err=1)
    def rival():
        with base.connect("pf104_rival") as other:
            base.actor(other,manager)
            reject(other,"El partido o la versión cambió antes de anotar.",d,c)
    with ThreadPoolExecutor(max_workers=1) as pool:
        with db.transaction():
            assert call(db,d,c)["version"]==1
            future=pool.submit(rival)
            for _ in range(100):
                db.execute("SELECT pg_stat_clear_snapshot()")
                if base.scalar(db,"SELECT EXISTS(SELECT FROM pg_stat_activity WHERE application_name='pf104_rival' AND wait_event_type='Lock')"):
                    break
                time.sleep(.04)
            else: raise AssertionError("No row lock")
        future.result(timeout=10)
    assert base.scalar(db,"SELECT count(*) FROM public.swl_game_events WHERE game_id=%s AND event_type='COMPOUND_OUT'",(game,))==1
    for undone in (False,True):
        if undone:
            assert base.scalar(db,undo,(game,1))["version"]==2
            assert base.board(db)==board
        try:
            revert(db)
        except psycopg.Error as ex:
            db.execute("ROLLBACK")
            assert ex.diag.message_primary=="PF104_HISTORICAL_EVENTS_REVERSION_BLOCKED",str(ex)
        else:
            raise AssertionError("Reversion unexpectedly permitted")
    print("PF104_CONCURRENCY_AND_HISTORICAL_GUARD_OK")
def main():
    with base.connect("pf104_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        pf.load(db)
        f=pf.functions["game_pitching"]
        db.execute(f["definition"])
        assert base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",(f["signature"],))==f["body_md5"]
        p.install(db)
        original=defs(db); rows=snapshot(db)
        install(db)
        assert snapshot(db)==rows
        installed=defs(db)
        assert all({k:v for k,v in a.items() if k!="prosrc"}=={k:v for k,v in installed[s].items() if k!="prosrc"} for s,a in original.items())
        assert base.scalar(db,"SELECT NOT has_function_privilege('anon','public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('authenticated','swl_private.pf103_record(uuid,bigint,uuid,jsonb)','EXECUTE')")
        print("PF104_INSTALL_8_METADATA_ROWS_SEQUENCES_OK")
        test_cases(db)
        invalid(db)
        p.fielding_case(db)
        p.official_runs(db)
        rows=snapshot(db)
        revert(db)
        assert defs(db)==original and snapshot(db)==rows
        print("PF104_REVERSION_EXACT_OK")
        install(db)
        concurrency(db)
        print("PF104_ISOLATED_OK")
if __name__=="__main__":
    main()
