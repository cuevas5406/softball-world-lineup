"""PF106-F private forced appeal, original FC subset. Requires approval.
"""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
b106=folder.parent/"106b_apelacion_revision"
spec=importlib.util.spec_from_file_location("pf106b",b106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="swl_private.pf106f_apply_force_fc(uuid,bigint,integer,integer,boolean,boolean,boolean)"
apply_call="SELECT swl_private.pf106f_apply_force_fc(%s,%s,%s,%s,%s,%s,%s)"
hashes={"instalacion.sql":"c1441a5b9f849fd03dc5fc9f732ca12d5f374263f7f89455b47cabff17be0f21","reversion.sql":"07fcf41c67e42901b38cd1139b6101eb900918f6e24b7b37aa733b900b65d762"}
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    assert sha256((b106/"ensayo.py").read_bytes()).hexdigest()=="9b0e27e01a6a5e9f90f2f4cb947864241109978d92997eed3152fac9ad9f1ae7"
    prior.verify()
    if sys.argv[1:]==["--verify-only"]: return
    prior.main()
    p106=prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,projection=p105.pf,p105.base,p105.projection
    game=p105.game
    with base.connect("pf106f_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((b106/"instalacion.sql").read_text(),prepare=False)
        before=p104.snapshot(db);defs=p104.defs(db)
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==before
        for role in ("anon","authenticated","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        safe={"0":1,"1":2,"3":4}
        tag=pf.retirement(2,4,"TAG")
        args=(game,1,1,2,True,True,True)
        def raw():
            return base.scalar(db,"SELECT to_jsonb(e) FROM public.swl_game_events e WHERE game_id=%s AND version=1",(game,))
        def pitch():
            return base.scalar(db,"SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY version),'[]') FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))
        def turns():
            return base.scalar(db,"SELECT jsonb_agg(to_jsonb(t) ORDER BY team_id) FROM public.swl_game_batting_turns t WHERE game_id=%s",(game,))
        def official():
            db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(game,))
            rows={str(r[0]):r[1:] for r in db.execute("SELECT player_id,ab,h,rbi,sf,r FROM swl_private.game_batting(%s,NULL)",(game,))}
            db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
            return rows
        with db.transaction(force_rollback=True):
            p104.seed(db,2,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
            assert pf.call(db,pf.play(safe,[tag],rbi=1,before=[3]))["version"]==1
            assert raw()["event_data"]["play_kind"]=="FIELDER_CHOICE"
            original=raw();board=base.board(db);pitches=pitch();turn=turns()
            assert board[9]==1
            fielding=projection.source(db)["events"][0]["event_data"]["fielding_credits"]
            baseline=p104.snapshot(db)
            base.reject(db,"PF106F_REVIEW_REQUIRED",apply_call,args[:4]+(False,True,True))
            base.reject(db,"PF106F_REVIEW_REQUIRED",apply_call,args[:6]+(False,))
            base.reject(db,"PF106_INPUT_OR_WINDOW",apply_call,args[:5]+(False,True))
            base.reject(db,"PF106B_STALE",apply_call,(game,0,*args[2:]))
            base.actor(db,base.opponent)
            base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",apply_call,args)
            base.actor(db,p105.manager)
            assert p104.snapshot(db)==baseline
            assert base.scalar(db,apply_call,args)["version"]==2
            assert raw()==original and pitch()==pitches and turns()==turn
            after=base.board(db)
            assert after[9]==0 and after[:8]==board[:8] and after[12:]==board[12:]
            for src in (projection.source(db),base.scalar(db,"SELECT public.swl_v57_spectator_box_source(%s)",(game,))):
                d=src["events"][0]["event_data"]
                assert (d["runs"],d["rbi"],d["ab"],d["sf"],d["play_kind"])==(0,0,1,0,"FIELDER_CHOICE")
                assert d["scoring_player_ids"]==[]
            assert projection.source(db)["events"][0]["event_data"]["fielding_credits"]==fielding
            assert official()[p105.batter]==(1,0,0,0,0)
            assert base.scalar(db,prior.undo_call,(game,2))["version"]==3
            assert base.board(db)==board and raw()==original and pitch()==pitches and turns()==turn
            assert official()[p105.batter]==(1,0,1,0,0)
            guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
            base.reject(db,"PF106F_HISTORICAL_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
        with db.transaction(force_rollback=True):
            p104.seed(db,2,3)
            db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=false WHERE id=%s",(game,))
            assert p104.call(db,p104.payload(1,safe,[tag],rbi=[3],before=[3]),p104.credit(po=1))["version"]==1
            baseline=p104.snapshot(db)
            base.reject(db,"PF106F_NOT_NO_HIT_FC",apply_call,args)
            assert p104.snapshot(db)==baseline
        print("PF106F_FORCE_FC_RUNS_UNDO_REJECTIONS_OK")
        current=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert p104.defs(db)==defs and p104.snapshot(db)==current
        assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,))
        print("PF106F_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
