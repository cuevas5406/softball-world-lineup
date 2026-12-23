"""Ensayo de la transacción conjunta en PostgreSQL desechable por loopback."""
import importlib.util
import sys
from pathlib import Path

folder = Path(__file__).resolve().parent
root = folder.parent

if len(sys.argv) != 4 or sys.argv[1] != "5432":
    raise SystemExit("Uso: ensayo_aislado.py 5432 INSTALACION REVERSION")
install, revert = (Path(p).read_text() for p in sys.argv[2:])
sys.argv[2:] = []
spec = importlib.util.spec_from_file_location("pf106", root / "106_apelacion_planificador/ensayo.py")
p106 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p106)

def main():
    p106.verify_files()
    p105 = p106.import_fixture()
    p104, pf, base, game = p105.prior, p105.pf, p105.base, p105.game
    plan = "SELECT swl_private.pf106l_plan_retained_clean(%s,%s,%s,%s,%s,%s)"
    apply = "SELECT public.swl_v59_apply_fourth_out_appeal(%s,%s,%s,%s,%s,%s,true)"
    undo = "SELECT public.swl_v59_undo_fourth_out_appeal(%s,%s)"
    with base.connect("pf106_consolidado_isolated") as db:
        assert base.scalar(db, "SELECT current_database()") == "swl_v59_isolated"
        assert base.scalar(db, "SHOW server_version_num") == "170011"
        assert base.scalar(db, "SELECT host(inet_server_addr())") == "127.0.0.1"
        assert base.scalar(db, "SELECT to_regclass('public.swl_live_games') IS NULL")
        pf.load(db)
        db.execute(pf.functions["game_pitching"]["definition"])
        catalog = p106.catalog(db, base)
        tables = db.execute("""SELECT format('%I.%I',n.nspname,c.relname)
            FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
            WHERE n.nspname IN ('public','swl_private','auth') AND c.relkind='r'
            ORDER BY 1""").fetchall()
        def rows():
            return [base.scalar(db, f"SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY to_jsonb(x)::text),'[]') FROM {table} x") for (table,) in tables]
        def sequences():
            return db.execute("SELECT schemaname,sequencename,last_value FROM pg_sequences ORDER BY 1,2").fetchall()
        baseline_rows = rows()
        before_sequences = sequences()
        db.execute(install,prepare=False)
        assert rows() == baseline_rows and sequences() == before_sequences
        print("MOTOR_17_INSTALL_OK")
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
        assert rows() == baseline_rows
        before_revert_sequences = sequences()
        print("MOTOR_APPEAL_BOX_AND_UNDO_OK")
        db.execute(revert,prepare=False)
        assert p106.catalog(db, base) == catalog and rows() == baseline_rows
        restored_sequences = sequences()
        assert all(row in before_revert_sequences for row in restored_sequences)
        assert [(s,n) for s,n,_ in restored_sequences] == [(s,n) for s,n,_ in before_sequences]
        assert base.scalar(db, "SELECT to_regprocedure('swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)') IS NULL")
        print("MOTOR_17_REVERSAL_OK")

if __name__ == "__main__":
    main()
