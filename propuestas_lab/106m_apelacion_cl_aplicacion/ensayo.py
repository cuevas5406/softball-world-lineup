"""PF106-M candidate. Isolated execution only after explicit authorization."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
root=folder.parent
l106=root/"106l_apelacion_cl_retenidas"
spec=importlib.util.spec_from_file_location("pf106l",l106/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
hashes={"instalacion.sql":"3126db9a8559ed9df98950303e854304e252fab320d8c7b70a6f4ebfb3ac3629","reversion.sql":"aab345883432a6f9c7562d4e4110d16ea46b7e21173b6cdca250edb3ccbc9c84"}
deps={"instalacion.sql":"063fda489cd3d4eb486d29e39738ad2e4d4283bb277ba1e281cd3b2ccaa3ce18","reversion.sql":"0878c4d2d57d1a8a0ca54f334f55af758a2a578c4906f81e9124d938addb4268","ensayo.py":"1c05adc095290991267870093c094d50ea6c22e7dba2e9f7198f9aaf30845c91"}
plan=prior.plan
apply="SELECT public.swl_v59_apply_fourth_out_appeal(%s,%s,%s,%s,%s,%s,true)"
undo="SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    for name,expected in deps.items():
        assert sha256((l106/name).read_bytes()).hexdigest()==expected,name
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    from psycopg.types.json import Jsonb
    p106=prior.prior.prior.prior.prior.prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base,projection=p105.pf,p105.base,p105.projection
    game=p105.game
    with base.connect("pf106m_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((l106/"instalacion.sql").read_text(),prepare=False)
        def defs():
            return base.scalar(db,"""SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.oid),'[]')
                FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                WHERE n.nspname IN ('public','swl_private','auth')""")
        snapshot=p104.snapshot(db);catalog=defs()
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==snapshot
        assert [{k:v for k,v in x.items() if k!="prosrc"} for x in defs()]==[{k:v for k,v in x.items() if k!="prosrc"} for x in catalog]
        def as_actor(sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            value=base.scalar(db,sql,args)
            db.execute("RESET ROLE")
            return value
        def reject(error,sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,error,sql,args)
            db.execute("RESET ROLE")
        for extra_hr in (False,True):
            with db.transaction(force_rollback=True):
                p104.seed(db,0,0)
                db.execute("UPDATE public.swl_live_games SET swl_cl_capture_enabled=true WHERE id=%s",(game,))
                def next_batter():
                    return base.scalar(db,"""SELECT l.lineup->(t.next_order-1)->>'player_id'
                        FROM public.swl_game_lineups l JOIN public.swl_game_batting_turns t
                          ON l.game_id=t.game_id AND l.team_id=t.team_id
                        WHERE l.game_id=%s AND l.team_id=%s""",(game,p105.fixture.away))
                def hit(version,bases,first=None,second=None,third=None):
                    player=next_batter()
                    result=base.scalar(db,"SELECT public.swl_v56_apply_hit(%s,%s,%s,%s,%s,%s,%s)",
                      (game,version,player,bases,first,second,third))
                    assert result["version"]==version+1
                    return player
                v=0
                prior_scorer=None
                if extra_hr:
                    prior_scorer=hit(v,4);v+=1
                hit(v,1);v+=1
                hit(v,1,2);v+=1
                hit(v,1,2,3);v+=1
                # Synthetic simple OUT, preserving actual runner state.
                # Prior HITs and final compound use the real archived RPCs.
                bidder=next_batter();pitcher=p105.fixture.pitcher
                v+=1
                db.execute("""INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
                    VALUES(%s,%s,%s,1,true,'OUT',%s,%s)""",
                    (game,p105.manager,p105.fixture.away,Jsonb(dict(batter_id=bidder,pitcher_id=pitcher,
                     runs=0,scoring_player_ids=[],plate_appearance_completed=True)),v))
                db.execute("""INSERT INTO public.swl_v56_pitching_events(game_id,version,pitcher_id,outs,strikes_out,walks,hits)
                    VALUES(%s,%s,%s,1,0,0,0)""",(game,v,pitcher))
                db.execute("UPDATE public.swl_live_games SET version=%s,outs=1,balls=0,strikes=0 WHERE id=%s",(v,game))
                db.execute("UPDATE public.swl_v56_runner_identity SET game_version=%s WHERE game_id=%s",(v,game))
                db.execute("UPDATE public.swl_game_batting_turns SET next_order=next_order+1 WHERE game_id=%s AND team_id=%s",(game,p105.fixture.away))
                retained=base.scalar(db,"SELECT swl_base_players[3]::text FROM public.swl_live_games WHERE id=%s",(game,))
                assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]),
                    version=v,batter_id=next_batter())["version"]==v+1
                v+=1
                args=(game,v,2,2,"EARLY_RETOUCH",True)
                before=p104.snapshot(db)
                expected={retained} | ({prior_scorer} if extra_hr else set())
                result=base.scalar(db,plan,args)
                assert result["apply_allowed"] is False and result["scope"]=="RETAINED_CLEAN_HALF"
                assert result["retained_runs"]==len(expected) and set(result["runs"])==expected
                assert all(x["pitcher_id"]==pitcher and x["pitcher"]==x["team"]=="EARNED" for x in result["runs"].values())
                assert base.scalar(db,plan,args)==result and p104.snapshot(db)==before
                board=base.board(db)
                raw=base.scalar(db,"SELECT jsonb_agg(to_jsonb(e) ORDER BY version) FROM public.swl_game_events e WHERE game_id=%s",(game,))
                pitches=base.scalar(db,"SELECT jsonb_agg(to_jsonb(p) ORDER BY version) FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))
                base.actor(db,base.opponent)
                reject("PF106B_NOT_ORIGINAL_SCORER",apply,args)
                base.actor(db,p105.manager)
                with db.transaction(force_rollback=True):
                    db.execute("UPDATE public.swl_live_games SET home_errors=1 WHERE id=%s",(game,))
                    unavailable=p104.snapshot(db)
                    reject("PF106L_UNSUPPORTED_HALF",apply,args)
                    assert p104.snapshot(db)==unavailable
                assert p104.snapshot(db)==before
                assert as_actor(apply,args)["version"]==v+1
                reject("PF106B_STALE",apply,args)
                marker=base.scalar(db,"SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=%s",(game,v+1))
                proof={k:x for k,x in result.items() if k not in ("game_id","appeal_plan","apply_allowed")}
                assert marker["appeal_cl_scope"]=="RETAINED_CLEAN_HALF" and marker["appeal_cl_review"]==proof
                assert base.board(db)[9]==len(expected)
                assert base.scalar(db,"SELECT jsonb_agg(to_jsonb(e) ORDER BY version) FROM public.swl_game_events e WHERE game_id=%s AND version<=%s",(game,v))==raw
                assert base.scalar(db,"SELECT jsonb_agg(to_jsonb(p) ORDER BY version) FROM public.swl_v56_pitching_events p WHERE game_id=%s",(game,))==pitches
                for rpc in ("swl_v59_spectator_box_source","swl_v57_spectator_box_source"):
                    src=as_actor("SELECT public."+rpc+"(%s)",(game,))
                    visible=next(e["event_data"] for e in src["events"] if e["version"]==v+1)
                    corrected=next(e["event_data"] for e in src["events"] if e["version"]==v)
                    assert visible["appeal_cl_review"]==proof and visible["appeal_cl_scope"]=="RETAINED_CLEAN_HALF"
                    assert "score_overlay" not in visible and "score_before" not in visible and "appeal_plan" not in visible
                    assert corrected["runs"]==1 and corrected["scoring_player_ids"]==[retained]
                assert as_actor(undo,(game,v+1))["version"]==v+2
                assert base.board(db)==board
                for rpc in ("swl_v59_spectator_box_source","swl_v57_spectator_box_source"):
                    src=as_actor("SELECT public."+rpc+"(%s)",(game,))
                    restored=next(e["event_data"] for e in src["events"] if e["version"]==v)
                    assert restored["runs"]==2 and "appeal_applied_version" not in restored
                guard=(folder/"reversion.sql").read_text().split("DO $guard$",1)[1].split("END $guard$;",1)[0]
                base.reject(db,"PF106M_HISTORICAL_REVERSION_BLOCKED","DO $guard$"+guard+"END $guard$;",None)
                print("PF106M_RETAINED_CL_APPLY_UNDO_OK","PRIOR_HR" if extra_hr else "PARTIAL_FINAL")
        baseline=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert defs()==catalog and p104.snapshot(db)==baseline
        print("PF106M_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
