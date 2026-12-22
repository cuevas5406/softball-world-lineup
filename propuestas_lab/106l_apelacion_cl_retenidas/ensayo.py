"""PF106-L private planner; isolated execution ONLY after explicit approval."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys
folder=Path(__file__).resolve().parent
root=folder.parent
k=root/"106k_apelacion_revision_defensiva"
hashes={"instalacion.sql":"063fda489cd3d4eb486d29e39738ad2e4d4283bb277ba1e281cd3b2ccaa3ce18","reversion.sql":"0878c4d2d57d1a8a0ca54f334f55af758a2a578c4906f81e9124d938addb4268"}
deps={"instalacion.sql":"df8782ec9684ebb74911b8653b4f847332e731ae33c01ed841b7590acffbe26b",
      "reversion.sql":"063a6eee39743f68861f6818048023ed8822eeb1a47915230bd6e52d73001b99",
      "ensayo.py":"c85c103fb0105e4ea8025e66a1177fcf00ac364f115a09a1fd32795f1eeccf54"}
spec=importlib.util.spec_from_file_location("pf106k",k/"ensayo.py")
prior=importlib.util.module_from_spec(spec)
spec.loader.exec_module(prior)
sig="swl_private.pf106l_plan_retained_clean(uuid,bigint,integer,integer,text,boolean)"
plan="SELECT swl_private.pf106l_plan_retained_clean(%s,%s,%s,%s,%s,%s)"
def main():
    for name,expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    for name,expected in deps.items():
        assert sha256((k/name).read_bytes()).hexdigest()==expected,name
    prior.main()
    if sys.argv[1:]==["--verify-only"]: return
    from psycopg.types.json import Jsonb
    p106=prior.prior.prior.prior.prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base=p105.pf,p105.base
    game=p105.game
    with base.connect("pf106l_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((k/"instalacion.sql").read_text(),prepare=False)
        def defs():
            return base.scalar(db,"""SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.oid),'[]')
                FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                WHERE n.nspname IN ('public','swl_private','auth')
                AND p.proname<>'pf106l_plan_retained_clean'""")
        snapshot=p104.snapshot(db);catalog=defs()
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==snapshot and defs()==catalog
        for role in ("anon","authenticated","service_role"):
            assert not base.scalar(db,"SELECT has_function_privilege(%s,%s,'EXECUTE')",(role,sig))
        assert base.scalar(db,"SELECT provolatile='s' AND NOT prosecdef FROM pg_proc WHERE oid=%s::regprocedure",(sig,))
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
                # Existing public write gate remains closed for retained CL.
                base.reject(db,"PF106B_CL_REVIEW_REQUIRED",
                    "SELECT public.swl_v59_apply_fourth_out_appeal(%s,%s,%s,%s,%s,%s,true)",args)
                base.actor(db,base.opponent)
                base.reject(db,"PF106B_NOT_ORIGINAL_SCORER",plan,args)
                base.actor(db,p105.manager)
                with db.transaction(force_rollback=True):
                    db.execute("UPDATE public.swl_live_games SET home_errors=1 WHERE id=%s",(game,))
                    base.reject(db,"PF106L_UNSUPPORTED_HALF",plan,args)
                with db.transaction(force_rollback=True):
                    db.execute("UPDATE public.swl_v56_pitching_events SET pitcher_id=%s WHERE game_id=%s AND version=1",(p104.p.first_base,game))
                    base.reject(db,"PF106L_UNSUPPORTED_EVIDENCE",plan,args)
                with db.transaction(force_rollback=True):
                    db.execute("UPDATE public.swl_game_events SET event_data=event_data||'{\"cl_evidence\":{}}'::jsonb WHERE game_id=%s AND version=1",(game,))
                    base.reject(db,"PF106L_UNSUPPORTED_EVIDENCE",plan,args)
                with db.transaction(force_rollback=True):
                    db.execute("UPDATE public.swl_game_events SET event_data=event_data||'{\"first_to\":3}'::jsonb WHERE game_id=%s AND version=1",(game,))
                    base.reject(db,"PF106L_RUN_IDENTITY",plan,args)
                assert p104.snapshot(db)==before
                print("PF106L_RETAINED_CLEAN_PLAN_OK","PRIOR_HR" if extra_hr else "PARTIAL_FINAL")
        baseline=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert defs()==catalog and p104.snapshot(db)==baseline
        assert base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,))
        print("PF106L_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
