"""PF106-I facade candidate, pending isolated authorization."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
h106=folder.parent/"106h_apelacion_hit_a_fc"
f106=folder.parent/"106f_apelacion_forzada_fc"
c106=folder.parent/"106c_apelacion_rpc"
spec=importlib.util.spec_from_file_location("pf106h",h106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="public.swl_v59_apply_hit_to_fc_appeal(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)"
undo_sig="public.swl_v59_undo_hit_to_fc_appeal(uuid,bigint)"
apply_call="SELECT public.swl_v59_apply_hit_to_fc_appeal(%s,%s,%s,%s,%s,%s,%s,%s)"
undo_call="SELECT public.swl_v59_undo_hit_to_fc_appeal(%s,%s)"
hashes={"instalacion.sql":"3d9f43982dcccd07bb1732892e360cc56aab7ea0ab5d141df890dab6da8d9c02","reversion.sql":"bd7bac51de688e1af09a083305cdad093b36f1e34755b2be2217b4a931ad8dd3"}
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((h106/"ensayo.py").read_bytes()).hexdigest()=="73c89f50a3d946476be70a00ceba894dd30877ef98865a91005586ca1151c3e9"
    assert sha256((c106/"instalacion.sql").read_bytes()).hexdigest()=="2771616b602655efa4a90a62102706f13ae7f76517ce0ba4f58a1b5a7b94456e"
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    p106=prior.prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,projection=p105.pf,p105.base,p105.projection
    game=p105.game
    with base.connect("pf106i_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((f106/"instalacion.sql").read_text(),prepare=False)
        db.execute((h106/"instalacion.sql").read_text(),prepare=False)
        db.execute((c106/"instalacion.sql").read_text(),prepare=False)
        before=p104.snapshot(db);defs=p104.defs(db)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        for signature in (sig,undo_sig):
            assert base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(signature,))
            for role in ("anon","service_role"):
                assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,signature))
        for signature in (prior.sig,prior.undo_sig):
            assert not base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(signature,))
        for hit in (1,2,3):
            with db.transaction(force_rollback=True):
                p104.seed(db,2,3)
                db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
                safe={"0":hit,"1":hit+1,"3":4}
                assert p104.call(db,p104.payload(hit,safe,[pf.retirement(2,4,"TAG")],rbi=[3],before=[3]),p104.credit(po=1))["version"]==1
                board=base.board(db)
                args=(game,1,1,2,True,True,True,True)
                base.actor(db,base.opponent)
                db.execute("SET LOCAL ROLE authenticated")
                base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args)
                db.execute("RESET ROLE")
                base.actor(db,p105.manager)
                db.execute("SET LOCAL ROLE authenticated")
                base.reject(db,"PF106H_REVIEW_REQUIRED",apply_call,args[:6]+(False,True))
                assert base.scalar(db,apply_call,args)["version"]==2
                base.reject(db,"PF106B_STALE",apply_call,args)
                base.reject(db,"PF106B_UNDO_SCORE_DRIFT","SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)",(game,2))
                db.execute("RESET ROLE")
                assert base.board(db)[9]==0 and base.board(db)[13]==0
                src=projection.source(db)
                assert src["events"][0]["event_data"]["play_kind"]=="FIELDER_CHOICE"
                assert src["pitches"][0]["hits"]==0
                base.actor(db,base.opponent)
                db.execute("SET LOCAL ROLE authenticated")
                base.reject(db,"PF106B_UNDO_NOT_ALLOWED",undo_call,(game,2))
                db.execute("RESET ROLE")
                base.actor(db,p105.manager)
                db.execute("SET LOCAL ROLE authenticated")
                assert base.scalar(db,undo_call,(game,2))["version"]==3
                db.execute("RESET ROLE")
                assert base.board(db)==board and projection.source(db)["pitches"][0]["hits"]==1
                print(f"PF106I_HIT_{hit}_ROLE_APPLY_UNDO_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.defs(db)==defs and p104.snapshot(db)==current
        for signature in (sig,undo_sig):
            assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(signature,))
        print("PF106I_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
