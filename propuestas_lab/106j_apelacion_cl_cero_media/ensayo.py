"""PF106-J candidate: isolated only after explicit authorization."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
root=folder.parent
i106=root/"106i_apelacion_hit_rpc"
spec=importlib.util.spec_from_file_location("pf106i",i106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
hashes={"instalacion.sql":"6887bd66f48eb6318d049490499d4f4fb922274b2debd6d4b6b9a51939b7c359","reversion.sql":"10484cab98b00b1ebb1734b9bc8481768b2e37c5fbb115b47e4d430a9a12bb4a"}
dependencies={
 "106i_apelacion_hit_rpc/ensayo.py":"8a56b06abcf68fd6badd348770ee5f84c4d374de009920af8a2830aded9df52c",
 "106d_apelacion_reclasifica_sf/instalacion.sql":"cb4467771cbaa504e3f8c114c1625a9ff0344e07b5919b8d0cd7fe65df9b754f",
 "106e_apelacion_sf_rpc/instalacion.sql":"eace5794e06cb0986dd6d6cbf0c0968c6380583e36d2f659c85fe193c5e591f0",
 "106g_apelacion_forzada_rpc/instalacion.sql":"3edb7d75fb2a0774b82aae8e38d5e1ec1851f8c3b362e8103a5544829e3ff08a",
 "106i_apelacion_hit_rpc/instalacion.sql":"3d9f43982dcccd07bb1732892e360cc56aab7ea0ab5d141df890dab6da8d9c02",
}
sigs=["swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)","swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean)","swl_private.pf106f_apply_force_fc(uuid,bigint,integer,integer,boolean,boolean,boolean)","swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)"]
guard_sig="swl_private.pf106j_assert_zero_half(public.swl_live_games,integer)"
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    for name,expected in dependencies.items():
        assert sha256((root/name).read_bytes()).hexdigest()==expected,name
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    p106=prior.prior.prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,projection=p105.pf,p105.base,p105.projection
    game=p105.game
    with base.connect("pf106j_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        for name in dependencies:
            if name.endswith(".sql"):
                db.execute((root/name).read_text(),prepare=False)
        def defs():
            return {s:base.scalar(db,"SELECT to_jsonb(p) FROM pg_proc p WHERE oid=%s::regprocedure",(s,)) for s in sigs}
        before=p104.snapshot(db);original=defs()
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        installed=defs()
        assert all({k:v for k,v in original[s].items() if k!="prosrc"}=={k:v for k,v in installed[s].items() if k!="prosrc"} for s in sigs)
        assert p104.snapshot(db)==before
        for role in ("anon","authenticated","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,guard_sig))
        undo="SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
        cases=[
          ("B","SELECT public.swl_v59_apply_fourth_out_appeal(%s,%s,%s,%s,%s,%s,%s)",(game,1,3,4,"MISSED_BASE",True,True),undo),
          ("D","SELECT public.swl_v59_apply_sf_to_ab_appeal(%s,%s,%s,%s,%s,%s,%s,%s)",(game,1,3,3,"EARLY_RETOUCH",True,True,True),undo),
          ("F","SELECT public.swl_v59_apply_force_fc_appeal(%s,%s,%s,%s,%s,%s,%s)",(game,1,1,2,True,True,True),undo),
          ("H",prior.apply_call,(game,1,1,2,True,True,True,True),prior.undo_call),
        ]
        def seed(label,prior_run=False,capture=True):
            p104.seed(db,1 if label=="D" else 2,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=%s WHERE id=%s",(capture,game))
            if prior_run:
                db.execute("UPDATE public.swl_live_games SET away_runs=1,away_innings='[1]' WHERE id=%s",(game,))
            safe={"0":1,"1":2,"3":4}
            tag=pf.retirement(2,4,"TAG")
            if label=="D":
                result=pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))
            elif label=="F":
                result=pf.call(db,pf.play(safe,[tag],rbi=1,before=[3]))
            else:
                result=p104.call(db,p104.payload(1,safe,[tag],rbi=[3],before=[3]),p104.credit(po=1))
            assert result["version"]==1
        def apply_as_actor(sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            result=base.scalar(db,sql,args)
            db.execute("RESET ROLE")
            return result
        def reject_as_actor(error,sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,error,sql,args)
            db.execute("RESET ROLE")
        for label,apply,args,undo_rpc in cases:
            with db.transaction(force_rollback=True):
                seed(label)
                board=base.board(db)
                raw=base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
                base.actor(db,base.opponent)
                reject_as_actor("PF106B_NOT_ORIGINAL_SCORER",apply,args)
                base.actor(db,p105.manager)
                if label=="D":
                    reject_as_actor("PF106B_CL_REVIEW_REQUIRED",cases[0][1],(game,1,2,2,"EARLY_RETOUCH",True,True))
                assert apply_as_actor(apply,args)["version"]==2
                assert base.board(db)[9]==0
                src=projection.source(db)
                assert src["events"][0]["event_data"]["runs"]==0
                assert src["events"][0]["event_data"]["scoring_player_ids"]==[]
                assert base.scalar(db,"SELECT event_data->>'appeal_cl_scope' FROM public.swl_game_events WHERE game_id=%s AND version=2",(game,))=="ZERO_HALF"
                assert base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))==raw
                assert apply_as_actor(undo_rpc,(game,2))["version"]==3
                assert base.board(db)==board
                guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
                base.reject(db,"PF106J_HISTORICAL_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
                print(f"PF106J_{label}_CL_ZERO_HALF_UNDO_OK")
            with db.transaction(force_rollback=True):
                seed(label,prior_run=True)
                baseline=p104.snapshot(db)
                reject_as_actor("PF106B_CL_REVIEW_REQUIRED",apply,args)
                assert p104.snapshot(db)==baseline
                print(f"PF106J_{label}_PRIOR_RUN_REJECTED_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==current and defs()==original
        assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(guard_sig,))
        print("PF106J_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
