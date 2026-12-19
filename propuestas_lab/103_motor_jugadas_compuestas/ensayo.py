"""Candidate, NOT executed. Requires isolated PostgreSQL 17.11 only (loopback).
Uses synthetic players and archived sports functions, not live data.
Run python ensayo.py PORT against an EMPTY swl_v59_isolated database.
"""
from pathlib import Path
import sys
from psycopg.types.json import Jsonb
import json

folder=Path(__file__).resolve().parent
sys.path.insert(0,str(folder.parent/"102_deshacer_hit"))
import ensayo_motor_real as prior
base,fixture,projection=prior.base,prior.fixture,prior.projection
game,manager,batter=fixture.game,fixture.manager,fixture.batter
meta=json.loads((folder/"motor_lab_metadatos.json").read_text())
functions={r["function_name"]:r for r in meta["functions"]}
patched=("swl_v59_record_fielding_play","swl_v57_undo_last_out","swl_v53_batting_stats","game_batting",
         "swl_v59_spectator_box_source","swl_v57_spectator_box_source","swl_v56_special_play")
record="SELECT public.swl_v59_record_fielding_play(%s,%s,'COMPOUND_OUT',%s,%s,%s)"
undo="SELECT public.swl_v57_undo_last_out(%s,%s)"

def retirement(source, at_base, kind):
    return dict(source=source,at_base=at_base,kind=kind)

f1=retirement(1,2,"FORCE")
f2=retirement(2,3,"FORCE")
f3=retirement(3,4,"FORCE")
b0=retirement(0,1,"BEFORE_FIRST")
catch=retirement(0,0,"CATCH")
tag1=retirement(1,2,"TAG")
def play(dest,outs,*,rbi=0,sf=False,before=None):
    v=dict(safe_destinations=dest,retirements=outs,rbi=rbi,sacrifice_fly=sf)
    if before is not None: v["runs_before_final_out"]=before
    return Jsonb(v)

def call(db, payload, version=0, batter_id=batter, credits=None):
    return base.scalar(db,record,(game,version,batter_id,payload,Jsonb(credits or [])))

def load(db):
    base.setup(db)
    prior.load_motor(db)
    # Exact captured functions used by the candidate, not hypothetical implementations.
    for name in (*patched,"swl_v59_event_fielding","v59_visible_fielding","swl_v56_validate_runner_identity"):
        f=functions[name]
        db.execute(f["definition"])
        assert base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",(f["signature"],))==f["body_md5"]
    db.execute("REVOKE ALL ON FUNCTION public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb) FROM PUBLIC,anon,service_role")
    db.execute("GRANT EXECUTE ON FUNCTION public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb) TO authenticated")

def main():
    with base.connect("swl_pf103_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        load(db)
        install=(folder/"instalacion.sql").read_text()
        revert=(folder/"reversion.sql").read_text()
        db.execute(install,prepare=False)
        assert base.scalar(db,"SELECT NOT has_table_privilege('authenticated','swl_private.pf103_before','SELECT') AND NOT has_function_privilege('anon','public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)','EXECUTE')")
        scenarios=[
          (0,1,play({"0":1},[f1]),1,0,"FIELDER_CHOICE",1),
          (0,2,play({"0":1},[f2,f1]),2,0,"DOUBLE_PLAY",1),
          (0,3,play({"0":1},[f3,f2,f1]),3,0,"TRIPLE_PLAY",1),
          (0,2,play({},[f2,f1,b0]),3,0,"TRIPLE_PLAY",1),
          (2,3,play({"0":1,"1":2,"3":4},[f2]),1,0,"FIELDER_CHOICE",1),
          (1,3,play({"2":3,"3":4},[catch,tag1],rbi=1,sf=True,before=[3]),2,1,"DOUBLE_PLAY",0),
        ]
        for prior_outs,occupied,payload,n,runs,kind,ab in scenarios:
            with db.transaction(force_rollback=True):
                board=fixture.seed(db,prior_outs,occupied)
                db.execute("SET LOCAL ROLE authenticated")
                assert call(db,payload)["version"]==1
                db.execute("RESET ROLE")
                event=base.scalar(db,"SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=1",(game,))
                assert (event["outs_added"],event["runs"],event["play_kind"],event["ab"])==(n,runs,kind,ab)
                pitch=base.scalar(db,"SELECT jsonb_build_array(outs,hits,walks,strikes_out) FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1",(game,))
                assert pitch==[n,0,0,0]
                assert projection.batting(db)[batter]["at_bats"]==ab
                assert projection.batting(db)[batter]["hits"]==0
                assert projection.batting(db)[batter]["plate_appearances"]==1
                public=projection.source(db)
                assert public["game"]["away_hits"]==0
                assert public["events"][0]["event_data"]["play_kind"]==kind
                base.actor(db,base.opponent)
                base.reject(db,"PF103_UNDO_NOT_ALLOWED",undo,(game,1))
                base.actor(db,manager)
                assert base.scalar(db,undo,(game,1))["version"]==2
                assert base.board(db)==board
                assert projection.batting(db)=={}
                assert projection.source(db)["pitches"]==[]
        with db.transaction(force_rollback=True):
            before=fixture.seed(db,0,2)
            base.reject(db,"PF103_FORCE_REMOVED",record,(game,0,batter,play({"0":1},[f1,f2]),Jsonb([])))
            base.reject(db,"PF103_RETIRED_SOURCE",record,(game,0,batter,play({"0":1,"2":2},[f1,f1]),Jsonb([])))
            base.reject(db,"PF103_DESTINATION_ORDER",record,(game,0,batter,play({"0":1},[f1]),Jsonb([])))
            assert base.board(db)==before
            assert call(db,play({"0":1},[f2,f1]))["version"]==1
            guard=revert[revert.index("DO $guard$"):revert.index("END $guard$;")+len("END $guard$;")]
            base.reject(db,"PF103_REVERSION_REQUIRES_DATA_PRESERVING_MIGRATION",guard,None)
        # No fixture data persisted thanks to force_rollback; migration can be reverted.
        db.execute(revert,prepare=False)
        assert base.scalar(db,"SELECT to_regclass('swl_private.pf103_before') IS NULL")
        for name in patched:
            f=functions[name]
            assert base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",(f["signature"],))==f["body_md5"]
        print("PF103_ISOLATED_OK")

if __name__=="__main__":
    main()
