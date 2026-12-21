"""PF106-E facade candidate. Only authorized loopback execution.
"""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
d106=folder.parent/"106d_apelacion_reclasifica_sf"
c106=folder.parent/"106c_apelacion_rpc"
spec=importlib.util.spec_from_file_location("pf106d",d106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="public.swl_v59_apply_sf_to_ab_appeal(uuid,bigint,integer,integer,text,boolean,boolean,boolean)"
apply_call="SELECT public.swl_v59_apply_sf_to_ab_appeal(%s,%s,%s,%s,%s,%s,%s,%s)"
undo_call="SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
hashes={
 "instalacion.sql":"eace5794e06cb0986dd6d6cbf0c0968c6380583e36d2f659c85fe193c5e591f0",
 "reversion.sql":"4a557677025a6fb0385f4eed48ccb984764efc2d3d68e88b2c41d0e1e81a68bb",
}
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((d106/"ensayo.py").read_bytes()).hexdigest()=="3ad036e66c412d83212b0993132b6f06cc083de8f469749add2b9702a3c408cd"
    assert sha256((c106/"instalacion.sql").read_bytes()).hexdigest()=="2771616b602655efa4a90a62102706f13ae7f76517ce0ba4f58a1b5a7b94456e"
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    p106=prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base=p105.pf,p105.base
    game=p105.game
    with base.connect("pf106e_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((c106/"instalacion.sql").read_text(),prepare=False)
        db.execute((d106/"instalacion.sql").read_text(),prepare=False)
        before=p104.snapshot(db);defs=p104.defs(db)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        assert base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(sig,))
        for role in ("anon","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        assert not base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(prior.sig,))
        with db.transaction(force_rollback=True):
            p104.seed(db,1,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
            assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
            board=base.board(db)
            args=(game,1,3,3,"EARLY_RETOUCH",True,True,True)
            base.actor(db,base.opponent)
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args)
            db.execute("RESET ROLE")
            base.actor(db,p105.manager)
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,"PF106D_REVIEW_REQUIRED",apply_call,args[:-2]+(False,True))
            assert base.scalar(db,apply_call,args)["version"]==2
            base.reject(db,"PF106B_STALE",apply_call,args)
            db.execute("RESET ROLE")
            assert base.board(db)[9]==0
            d=p105.projection.source(db)["events"][0]["event_data"]
            assert (d["runs"],d["rbi"],d["ab"],d["sf"])==(0,0,1,0)
            base.actor(db,p105.manager)
            db.execute("SET LOCAL ROLE authenticated")
            assert base.scalar(db,undo_call,(game,2))["version"]==3
            db.execute("RESET ROLE")
            assert base.board(db)==board
            d=p105.projection.source(db)["events"][0]["event_data"]
            assert (d["runs"],d["rbi"],d["ab"],d["sf"])==(2,2,0,1)
        print("PF106E_ROLE_SF_APPLY_UNDO_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.defs(db)==defs and p104.snapshot(db)==current
        assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,))
        print("PF106E_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
