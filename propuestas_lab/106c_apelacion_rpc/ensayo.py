"""PF106-C RPC candidate: separate authorization before execution.
Run against disposable PostgreSQL 17.11 loopback only; no Supabase remote.
"""
from pathlib import Path
from hashlib import sha256
import importlib.util

folder=Path(__file__).resolve().parent
b106=folder.parent/"106b_apelacion_revision"
spec=importlib.util.spec_from_file_location("pf106b",b106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)

apply_sig="public.swl_v59_apply_fourth_out_appeal(uuid,bigint,integer,integer,text,boolean,boolean)"
undo_sig="public.swl_v59_undo_fourth_out_appeal(uuid,bigint)"
apply_call="SELECT public.swl_v59_apply_fourth_out_appeal(%s,%s,%s,%s,%s,%s,%s)"
undo_call="SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
hashes={
 "instalacion.sql":"2771616b602655efa4a90a62102706f13ae7f76517ce0ba4f58a1b5a7b94456e",
 "reversion.sql":"f4377aaba6cd2c869c0147a25884cbd99a734246fbebb7851502672378531d98",
}

def main():
    for f,h in hashes.items():
        assert sha256((folder/f).read_bytes()).hexdigest()==h,f
    prior.main()
    p106=prior.load_prior(); p105=p106.import_fixture()
    p104=p105.prior; pf,base=p105.pf,p105.base
    game=p105.game
    with base.connect("pf106c_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((b106/"instalacion.sql").read_text(),prepare=False)
        before=p104.snapshot(db); defs=p104.defs(db)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        for sig in (apply_sig,undo_sig):
            assert base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(sig,))
            for role in ("anon","service_role"):
                assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        for sig in prior.signatures:
            assert not base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(sig,))
        with db.transaction(force_rollback=True):
            p104.seed(db,1,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
            assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
            board=base.board(db)
            args=(game,1,2,2,"EARLY_RETOUCH",True,True)
            def raw():
                return base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
            original=raw()
            base.actor(db,base.opponent)
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args)
            db.execute("RESET ROLE")
            base.actor(db,p105.manager)
            db.execute("SET LOCAL ROLE authenticated")
            assert base.scalar(db,apply_call,args)["version"]==2
            base.reject(db,"PF106B_STALE",apply_call,args)
            db.execute("RESET ROLE")
            assert base.board(db)[9]==1 and raw()==original
            base.actor(db,p105.manager)
            db.execute("SET LOCAL ROLE authenticated")
            assert base.scalar(db,undo_call,(game,2))["version"]==3
            db.execute("RESET ROLE")
            assert base.board(db)==board and raw()==original
        print("PF106C_ROLE_APPLY_UNDO_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==current and p104.defs(db)==defs
        assert all(base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,)) for sig in (apply_sig,undo_sig))
        print("PF106C_ISOLATED_REVERSAL_OK")

if __name__=="__main__": main()
