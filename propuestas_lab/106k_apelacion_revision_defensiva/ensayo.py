"""PF106-K: candidate isolated harness, run only with explicit authorization."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
root=folder.parent
j=root/"106j_apelacion_cl_cero_media"
hashes={"instalacion.sql":"d2648493d65c991719b541a22fdd55445982e1b0c3eb419db026d2955ea887c4","reversion.sql":"063a6eee39743f68861f6818048023ed8822eeb1a47915230bd6e52d73001b99"}
spec=importlib.util.spec_from_file_location("pf106j",j/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="public.swl_v59_apply_reviewed_defense_appeal(uuid,bigint,text,integer,integer,text,boolean,boolean,boolean,boolean,jsonb)"
helper="swl_private.pf106k_restore_defense(uuid,public.swl_game_events)"
undo_sigs=["swl_private.pf106_undo_fourth_out(uuid,bigint)","swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)"]
apply="SELECT public.swl_v59_apply_reviewed_defense_appeal(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)"
undo="SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((j/"ensayo.py").read_bytes()).hexdigest()=="b4edbd3c6de12abceba3f2f832e20caace31166d3aa3622856b124a89cf0010d"
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    from psycopg.types.json import Jsonb
    p106=prior.prior.prior.prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,projection=p105.pf,p105.base,p105.projection
    game=p105.game
    f,s=p104.p.first_base,p104.p.second_base
    def credit(id,pos,po=0,a=False,e=0):
        return dict(player_id=id,position=pos,putouts=po,assist=a,errors=e)
    cases=[("ORDINARY",3,4,"MISSED_BASE",False,False),
           ("SF_TO_AB",3,3,"EARLY_RETOUCH",False,True),
           ("FORCE_FC",1,2,"MISSED_BASE",True,False),
           ("HIT_TO_FC",1,2,"MISSED_BASE",True,True)]
    with base.connect("pf106k_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((j/"instalacion.sql").read_text(),prepare=False)
        def defs():
            return {x:base.scalar(db,"SELECT to_jsonb(p) FROM pg_proc p WHERE oid=%s::regprocedure",(x,)) for x in undo_sigs}
        before=p104.snapshot(db);original_defs=defs()
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        assert all({k:v for k,v in original_defs[x].items() if k!="prosrc"}=={k:v for k,v in defs()[x].items() if k!="prosrc"} for x in undo_sigs)
        assert base.scalar(db,"SELECT has_function_privilege('authenticated',%s,'EXECUTE')",(sig,))
        for role in ("anon","authenticated","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,helper))
            if role!="authenticated":
                assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        def as_actor(sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            result=base.scalar(db,sql,args)
            db.execute("RESET ROLE")
            return result
        def reject(error,sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,error,sql,args)
            db.execute("RESET ROLE")
        for mode,source,bag,kind,force,classification in cases:
            with db.transaction(force_rollback=True):
                p104.seed(db,1 if mode=="SF_TO_AB" else 2,3)
                db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
                db.execute("INSERT INTO public.players(id,first_name,last_name) VALUES(%s,'Defensa','2B') ON CONFLICT(id) DO NOTHING",(s,))
                db.execute("UPDATE public.swl_game_lineups SET defensive_positions=defensive_positions||jsonb_build_object(%s::text,'2B') WHERE game_id=%s AND team_id=%s",(s,game,p105.fixture.home))
                safe={"0":1,"1":2,"3":4}; tag=pf.retirement(2,4,"TAG")
                if mode=="SF_TO_AB":
                    old=[credit(f,"1B",1),credit(s,"2B",1)]
                    new=[credit(f,"1B",2),credit(s,"2B",a=True)]
                    result=pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]),credits=old)
                else:
                    old=[credit(f,"1B",1),credit(s,"2B",a=True)]
                    new=[credit(f,"1B",a=True),credit(s,"2B",1)]
                    if mode=="FORCE_FC":
                        result=pf.call(db,pf.play(safe,[tag],rbi=1,before=[3]),credits=old)
                    else:
                        if mode=="ORDINARY":
                            old[1]=credit(s,"2B",e=1);new[0]=credit(f,"1B",e=1)
                        result=p104.call(db,p104.payload(1,safe,[tag],rbi=[3],before=[3]),old)
                assert result["version"]==1
                board=base.board(db)
                raw=base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
                def stored():
                    return base.scalar(db,"SELECT f.credits FROM swl_private.v59_fielding_event f WHERE event_id=%s",(raw["id"],))
                before_credits=stored()
                args=(game,1,mode,source,bag,kind,True,force,classification,True)
                def send(records):return args+(Jsonb(records),)
                base.actor(db,base.opponent)
                reject("PF106B_NOT_ORIGINAL_SCORER",apply,send(new))
                base.actor(db,p105.manager)
                reject("PF106K_REVIEW_REQUIRED",apply,args[:-1]+(False,Jsonb(new)))
                reject("PF106K_FIELDER_NOT_PROVEN",apply,send([dict(new[0],position="SS"),new[1]]))
                reject("PF106K_OUT_TOTAL_CHANGED",apply,send([dict(new[0],putouts=1 if mode!="SF_TO_AB" else 1),new[1]]))
                reject("PF106K_ERROR_TOTAL_CHANGED",apply,send([dict(new[0],errors=0 if mode=="ORDINARY" else 1,assist=mode=="ORDINARY"),new[1]] if mode in ("ORDINARY","SF_TO_AB") else [new[0],dict(new[1],errors=1)]))
                assert stored()==before_credits
                assert as_actor(apply,send(new))["version"]==2
                reject("PF106B_STALE",apply,send(new))
                assert base.board(db)[9]==0 and base.board(db)[14]==board[14]
                canonical=[dict(x,reviewed=True) for x in new]
                assert stored()==canonical
                assert base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))==raw
                src=projection.source(db)["events"][0]["event_data"]
                assert src.get("swl_fielding_route") is None
                assert {x["player_id"]:(x["putouts"],x["assist"],x["errors"]) for x in src["fielding_credits"]}=={x["player_id"]:(x["putouts"],x["assist"],x["errors"]) for x in canonical}
                undo_rpc=prior.prior.undo_call if mode=="HIT_TO_FC" else undo
                with db.transaction(force_rollback=True):
                    db.execute("UPDATE swl_private.v59_fielding_event SET credits=%s WHERE event_id=%s",(Jsonb(before_credits),raw["id"]))
                    reject("PF106K_DEFENSE_DRIFT",undo_rpc,(game,2))
                assert as_actor(undo_rpc,(game,2))["version"]==3
                assert base.board(db)==board and stored()==before_credits
                guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
                base.reject(db,"PF106K_HISTORICAL_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
                print("PF106K_REVIEW_UNDO_OK",mode)
        baseline=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert defs()==original_defs and p104.snapshot(db)==baseline
        for x in (sig,helper):
            assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(x,))
        print("PF106K_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
