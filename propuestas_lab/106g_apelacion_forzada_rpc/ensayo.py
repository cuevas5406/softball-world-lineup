"""PF106-G facade candidate; only authorized isolated execution."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
f106=folder.parent/"106f_apelacion_forzada_fc"
c106=folder.parent/"106c_apelacion_rpc"
spec=importlib.util.spec_from_file_location("pf106f",f106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="public.swl_v59_apply_force_fc_appeal(uuid,bigint,integer,integer,boolean,boolean,boolean)"
apply_call="SELECT public.swl_v59_apply_force_fc_appeal(%s,%s,%s,%s,%s,%s,%s)"
undo_call="SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
hashes={"instalacion.sql":"3edb7d75fb2a0774b82aae8e38d5e1ec1851f8c3b362e8103a5544829e3ff08a","reversion.sql":"9ac4aa6f43a7dd44b6987744ba38883e3fac9063efcb5e12fa4ead6bc26fa810"}
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((f106/"ensayo.py").read_bytes()).hexdigest()=="a73265c719e3ccaebbeeedad1b2c8940fa360cf0e3c1ced2fcf9c42519495262"
    assert sha256((c106/"instalacion.sql").read_bytes()).hexdigest()=="2771616b602655efa4a90a62102706f13ae7f76517ce0ba4f58a1b5a7b94456e"
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    p106=prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base=p105.pf,p105.base
    game=p105.game
    with base.connect("pf106g_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((c106/"instalacion.sql").read_text(),prepare=False)
        db.execute((f106/"instalacion.sql").read_text(),prepare=False)
        before=p104.snapshot(db);defs=p104.defs(db)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        assert base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(sig,))
        for role in ("anon","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        assert not base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(prior.sig,))
        with db.transaction(force_rollback=True):
            p104.seed(db,2,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
            safe={"0":1,"1":2,"3":4}
            assert pf.call(db,pf.play(safe,[pf.retirement(2,4,"TAG")],rbi=1,before=[3]))["version"]==1
            board=base.board(db)
            args=(game,1,1,2,True,True,True)
            base.actor(db,base.opponent)
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args)
            db.execute("RESET ROLE")
            base.actor(db,p105.manager)
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,"PF106F_REVIEW_REQUIRED",apply_call,args[:4]+(False,True,True))
            assert base.scalar(db,apply_call,args)["version"]==2
            base.reject(db,"PF106B_STALE",apply_call,args)
            db.execute("RESET ROLE")
            assert base.board(db)[9]==0
            d=p105.projection.source(db)["events"][0]["event_data"]
            assert (d["runs"],d["rbi"],d["ab"],d["sf"],d["play_kind"])==(0,0,1,0,"FIELDER_CHOICE")
            base.actor(db,p105.manager)
            db.execute("SET LOCAL ROLE authenticated")
            assert base.scalar(db,undo_call,(game,2))["version"]==3
            db.execute("RESET ROLE")
            assert base.board(db)==board
        print("PF106G_ROLE_FORCE_APPLY_UNDO_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.defs(db)==defs and p104.snapshot(db)==current
        assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,))
        print("PF106G_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
