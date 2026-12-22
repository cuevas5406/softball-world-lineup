"""PF106-N candidate. Isolated execution only after explicit authorization."""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys

folder=Path(__file__).resolve().parent
root=folder.parent
m106=root/"106m_apelacion_cl_aplicacion"
l106=root/"106l_apelacion_cl_retenidas"
hashes={'instalacion.sql': 'dafe9f29a6ae6276a7ad1a0bcc3d2bf42231a9b3436a5e4b35d0c67cdd664628', 'reversion.sql': '32f53b3087fec80d5bc71c1ac9d2ad0963747d5ed618218ecf8f63794ec090e0'}
def main():
    for name, expected in hashes.items():
        assert sha256((folder/name).read_bytes()).hexdigest()==expected,name
    if sys.argv[1:]==["--verify-only"]:
        return
    if (len(sys.argv)!=3 or sys.argv[1]!="--authorized-isolated"
        or not sys.argv[2].isdigit() or not 1<=int(sys.argv[2])<=65535):
        raise SystemExit("Requires explicit authorization. Usage: ensayo.py --authorized-isolated PORT")
    del sys.argv[1]
    spec=importlib.util.spec_from_file_location("pf106m",m106/"ensayo.py")
    prior=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(prior)
    plan, apply, undo = prior.plan, prior.apply, prior.undo
    prior.main()
    p106=prior.prior.prior.prior.prior.prior.prior.prior.load_prior();p105=p106.import_fixture()
    p104=p105.prior;pf,base=p105.pf,p105.base
    game=p105.game
    with base.connect("pf106n_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        db.execute((l106/"instalacion.sql").read_text(),prepare=False)
        db.execute((m106/"instalacion.sql").read_text(),prepare=False)
        def defs():
            return base.scalar(db,"""SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.oid),'[]')
                FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                WHERE n.nspname IN ('public','swl_private','auth')""")
        snapshot=p104.snapshot(db);catalog=defs()
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        assert p104.snapshot(db)==snapshot
        changed = [(old,new) for old,new in zip(catalog,defs(),strict=True) if old!=new]
        assert len(changed)==1
        old,new=changed[0]
        assert old["proname"]=="pf106l_plan_retained_clean"
        assert {k:v for k,v in old.items() if k!="prosrc"}=={k:v for k,v in new.items() if k!="prosrc"}
        def as_actor(sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            value=base.scalar(db,sql,args)
            db.execute("RESET ROLE")
            return value
        def reject(error,sql,args):
            db.execute("SET LOCAL ROLE authenticated")
            base.reject(db,error,sql,args)
            db.execute("RESET ROLE")
        for prior_fly in (True, False):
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
                hit(v,1);v+=1
                hit(v,1,2);v+=1
                hit(v,1,2,3);v+=1
                pitcher=p105.fixture.pitcher
                prior_scorer=base.scalar(db,"SELECT swl_base_players[3]::text FROM public.swl_live_games WHERE id=%s",(game,))
                if prior_fly:
                    play=pf.play({"1":1,"2":2,"3":4},[pf.catch],rbi=1,sf=True)
                else:
                    play=pf.play({"0":1,"2":3,"3":4},
                                 [{"source":1,"at_base":2,"kind":"FORCE"}],rbi=1)
                assert pf.call(db,play,version=v,batter_id=next_batter())["version"]==v+1
                v+=1
                prior_version=v
                if prior_fly:
                    hit(v,1,2,3)
                else:
                    hit(v,1,2,None,3)
                v+=1
                retained=base.scalar(db,"SELECT swl_base_players[3]::text FROM public.swl_live_games WHERE id=%s",(game,))
                assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]),
                    version=v,batter_id=next_batter())["version"]==v+1
                v+=1
                args=(game,v,2,2,"EARLY_RETOUCH",True)
                before=p104.snapshot(db)
                expected={retained,prior_scorer}
                result=base.scalar(db,plan,args)
                assert result["runs"][prior_scorer]["version"]==prior_version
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
                with db.transaction(force_rollback=True):
                    db.execute("DELETE FROM swl_private.pf103_before WHERE game_id=%s AND version=%s",(game,prior_version))
                    unavailable=p104.snapshot(db)
                    reject("PF106N_COMPOUND_SNAPSHOT",apply,args)
                    assert p104.snapshot(db)==unavailable
                with db.transaction(force_rollback=True):
                    db.execute("""UPDATE public.swl_game_events
                       SET event_data=jsonb_set(event_data,'{out_runner_ids}','[]')
                       WHERE game_id=%s AND version=%s""",(game,prior_version))
                    unavailable=p104.snapshot(db)
                    reject("PF106N_COMPOUND_IDENTITY",apply,args)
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
        baseline=p104.snapshot(db)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert defs()==catalog and p104.snapshot(db)==baseline
        print("PF106N_ISOLATED_REVERSAL_OK")
if __name__=="__main__":main()
