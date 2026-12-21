"""PF106-H isolated candidate; no execution without authorization."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
f106=folder.parent/"106f_apelacion_forzada_fc"
spec=importlib.util.spec_from_file_location("pf106f",f106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)"
undo_sig="swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)"
apply_call="SELECT swl_private.pf106h_apply_force_hit_to_fc(%s,%s,%s,%s,%s,%s,%s,%s)"
undo_call="SELECT swl_private.pf106h_undo_force_hit_to_fc(%s,%s)"
hashes={"instalacion.sql":"c2bcfeb2be1e6ffe358b5fce35bb7ce03f67ba120307f2ba241aa568a8f4a5e2","reversion.sql":"13baba7ef6f5e5c49c50bf24c0ff21c8bdb79d4af4fa6162017894cf802a098d"}
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((f106/"ensayo.py").read_bytes()).hexdigest()=="a73265c719e3ccaebbeeedad1b2c8940fa360cf0e3c1ced2fcf9c42519495262"
    if sys.argv[1:]==["--verify-only"]:
        prior.main()
        return
    prior.main()
    p106=prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,projection=p105.pf,p105.base,p105.projection
    game=p105.game
    with base.connect("pf106h_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        before=p104.snapshot(db);defs=p104.defs(db)
        db.execute((f106/"instalacion.sql").read_text(),prepare=False)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        for role in ("anon","authenticated","service_role"):
            for signature in (sig,undo_sig):
                assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,signature))
        tag=pf.retirement(2,4,"TAG")
        args=(game,1,1,2,True,True,True,True)
        def raw():
            return base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
        def pitch():
            return base.scalar(db,"SELECT to_jsonb(p) FROM public.swl_v56_pitching_events p WHERE game_id=%s AND version=1",(game,))
        def turns():
            return base.scalar(db,"SELECT jsonb_agg(to_jsonb(t) ORDER BY team_id) FROM public.swl_game_batting_turns t WHERE game_id=%s",(game,))
        def official():
            db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(game,))
            rows={str(r[0]):r[1:] for r in db.execute("SELECT player_id,ab,h,rbi,sf,r FROM swl_private.game_batting(%s,NULL)",(game,))}
            p=base.scalar(db,"SELECT jsonb_build_array(outs,h,bb,k) FROM swl_private.game_pitching(%s,NULL)",(game,))
            db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
            return rows[p105.batter],p
        for hit in (1,2,3):
            with db.transaction(force_rollback=True):
                p104.seed(db,2,3)
                db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
                safe={"0":hit,"1":hit+1,"3":4}
                # A runner starting behind the tagged runner cannot score before that third out.
                scored=[3]
                if hit==3:
                    invalid=p104.payload(hit,safe,[tag],rbi=[3,1],before=[3,1])
                    p104.reject(db,"PF103_TIME_SOURCE",invalid,p104.credit(po=1))
                assert p104.call(db,p104.payload(hit,safe,[tag],rbi=scored,before=scored),p104.credit(po=1))["version"]==1
                original=raw();board=base.board(db);pitches=pitch();turn=turns()
                assert board[9]==len(scored) and board[13]==1 and pitches["hits"]==1
                fielding=projection.source(db)["events"][0]["event_data"]["fielding_credits"]
                baseline=p104.snapshot(db)
                base.reject(db,"PF106H_REVIEW_REQUIRED",apply_call,args[:4]+(False,True,True,True))
                base.reject(db,"PF106H_REVIEW_REQUIRED",apply_call,args[:6]+(False,True))
                base.reject(db,"PF106H_REVIEW_REQUIRED",apply_call,args[:7]+(False,))
                base.reject(db,"PF106_INPUT_OR_WINDOW",apply_call,args[:5]+(False,True,True))
                base.reject(db,"PF106B_STALE",apply_call,(game,0,*args[2:]))
                base.actor(db,base.opponent)
                base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args)
                base.actor(db,p105.manager)
                assert p104.snapshot(db)==baseline
                assert base.scalar(db,apply_call,args)["version"]==2
                assert raw()==original and pitch()==dict(pitches,hits=0) and turns()==turn
                after=base.board(db)
                assert after[9]==0 and after[13]==0 and after[:8]==board[:8] and after[14:]==board[14:]
                for src in (projection.source(db),base.scalar(db,"SELECT public.swl_v57_spectator_box_source(%s)",(game,))):
                    d=src["events"][0]["event_data"]
                    assert (d["runs"],d["rbi"],d["ab"],d["sf"],d["play_kind"],d["batter_base"])==(0,0,1,0,"FIELDER_CHOICE",0)
                    assert d["scoring_player_ids"]==[]
                    assert src["pitches"][0]["hits"]==0
                assert projection.source(db)["events"][0]["event_data"]["fielding_credits"]==fielding
                assert official()==((1,0,0,0,0),[1,0,0,0])
                base.reject(db,"PF106B_UNDO_SCORE_DRIFT",prior.prior.undo_call,(game,2))
                base.actor(db,base.opponent)
                base.reject(db,"PF106B_UNDO_NOT_ALLOWED",undo_call,(game,2))
                base.actor(db,p105.manager)
                assert base.scalar(db,undo_call,(game,2))["version"]==3
                assert base.board(db)==board and raw()==original and pitch()==pitches and turns()==turn
                assert official()==((1,1,len(scored),0,0),[1,1,0,0])
                guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
                base.reject(db,"PF106H_HISTORICAL_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
                print(f"PF106H_HIT_{hit}_TO_FC_UNDO_OK")
        print("PF106H_HIT_TO_FC_UNDO_REJECTIONS_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        db.execute((f106/"reversion.sql").read_text(),prepare=False)
        assert p104.defs(db)==defs and p104.snapshot(db)==current
        for signature in (sig,undo_sig):
            assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(signature,))
        print("PF106H_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
