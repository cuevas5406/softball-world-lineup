"""PF106-A isolated harness; NOT authorized by publication.
Run only after specific approval, against EMPTY loopback PostgreSQL 17.11.
No LAB URLs, credentials, secrets, or remote connection. Synthetic fixture.
"""
from pathlib import Path
from hashlib import sha256
import importlib.util
import sys

folder = Path(__file__).resolve().parent
root = folder.parent
hashes = {
    "103_motor_jugadas_compuestas/instalacion.sql": "b0392311518398c90766de48d951723a73e3641fb7460a118a3ac310679aa720",
    "103_motor_jugadas_compuestas/reversion.sql": "f2c0a78587c3e6960eb972eda1d0ebdbff54f1629598ea55bb84fe3c685b3e03",
    "104_motor_batazos_mixtos/instalacion.sql": "313b401339808efbdcf63f6b96a2655c6794043535ae002620dda7b76237b1c7",
    "104_motor_batazos_mixtos/reversion.sql": "b078be38d5ea58b9e019742ab0ea9a582bee699abf6c9aa49bbb63528bdfbb6e",
    "105_tercer_strike_no_retenido/instalacion.sql": "474e5c8e42c1b5728a9680400fc2ef0a4917b9372cc55b072ecc2f3291529a4c",
    "105_tercer_strike_no_retenido/reversion.sql": "85814c5f4e724cff8fc87d076b9efd6275ebe0e06fa3f5b9fb76fac10c7098c3",
    "106_apelacion_planificador/instalacion.sql": "03b4b91d2fb29af4202d3d301193530327e36d1cc3e4dc155d1fcca9c124e5d6",
    "106_apelacion_planificador/reversion.sql": "da7bac1ec84d83ecc6d069d550d863b85e4a8b0589c48ee3ba9a9450883d9d2e",
    "106_apelacion_planificador/pruebas.sql": "3057b83d7953644aa6caa6d110c89bec555b972d881bae21108f8db8a5825e38",
}

def verify_files():
    for name, expected in hashes.items():
        assert sha256((root/name).read_bytes()).hexdigest() == expected, name
    print("PF106_NINE_IMMUTABLE_SHA256_OK")

def import_fixture():
    spec = importlib.util.spec_from_file_location("pf105",root/"105_tercer_strike_no_retenido"/"ensayo.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module

plan_signature = "swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)"
delta_signature = "swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean)"
plan = "SELECT swl_private.pf106_plan_fourth_out(%s,%s,%s,%s,%s,%s,%s)"

def catalog(db,base):
    # All pre-existing function metadata and relation metadata in the fixture schemas.
    return (
        base.scalar(db,"""SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.oid),'[]')
            FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
            WHERE n.nspname IN ('public','swl_private','auth')
              AND p.oid NOT IN (SELECT f.oid FROM pg_proc f JOIN pg_namespace fn ON fn.oid=f.pronamespace
                 WHERE fn.nspname='swl_private' AND f.proname IN ('pf106_plan_fourth_out','pf106_fourth_out_delta'))"""),
        base.scalar(db,"""SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.oid),'[]')
            FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
            WHERE n.nspname IN ('public','swl_private','auth')"""),
        base.scalar(db,"""SELECT coalesce(jsonb_agg(to_jsonb(n) ORDER BY n.oid),'[]')
            FROM pg_namespace n WHERE n.nspname IN ('public','swl_private','auth')"""),
    )

def apply(db,name):
    db.execute((folder/name).read_text(),prepare=False)

def exercise(db,p105):
    p104=p105.prior
    pf,base,fixture,projection=p105.pf,p105.base,p105.fixture,p105.projection
    game=p105.game
    def args(source=2,base_no=2,kind="EARLY_RETOUCH",force=False,window=True,version=1):
        return (game,version,source,base_no,kind,force,window)
    def read(*a,**kw):
        return base.scalar(db,plan,args(*a,**kw))
    def reject(message,*a,**kw):
        base.reject(db,message,plan,args(*a,**kw))
    def unchanged(baseline):
        assert p104.snapshot(db)==baseline, "Planner mutated fixture rows or sequences"

    # Actual compound fly catch + tag, two scorers observed before the last out.
    # The fourth-out retouch appeal against runner from second removes that
    # run only. Runner from third precedes them and remains credited.
    with db.transaction(force_rollback=True):
        p104.seed(db,1,3)
        db.execute("SET LOCAL ROLE authenticated")
        assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=2,sf=True,before=[2,3]))["version"]==1
        db.execute("RESET ROLE")
        board=base.board(db)
        assert board[3]==0 and board[1] is False and board[9]==2, board
        original=p104.snapshot(db)
        delta=read()
        assert delta["removed_scorer_ids"]==[fixture.runners[1]]
        assert delta["retained_scorer_ids"]==[fixture.runners[2]]
        assert delta["runs_delta"]==delta["rbi_delta"]==-1
        assert delta["original_version"]==1 and delta["original_is_top"] is True
        assert delta["original_batter_id"]==p105.batter and delta["original_pitcher_id"]==fixture.pitcher
        assert delta["outs_delta"]==delta["pitching_outs_delta"]==delta["pa_delta"]==delta["pitch_delta"]==0
        assert delta["apply_allowed"] is False and delta["requires_scoring_review"] is True
        assert read()==delta
        both=read(source=3,base_no=3)
        assert both["removed_scorer_ids"]==fixture.runners[1:]
        assert both["runs_delta"]==both["rbi_delta"]==-2
        assert projection.batting(db)[p105.batter]["plate_appearances"]==1
        assert base.scalar(db,"SELECT outs FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1",(game,))==2
        reject("PF106_STALE_OR_FINAL",version=0)
        reject("PF106_INPUT_OR_WINDOW",window=False)
        reject("PF106_INELIGIBLE_RUNNER",source=1,base_no=1)
        reject("PF106_INVALID_RULING",base_no=3,kind="MISSED_BASE",force=True)
        unchanged(original)
        # Catalog privileges are checked independently by pruebas.sql;
        # confirm ordinary application roles cannot actually call it.
        for role in ("anon","authenticated","service_role"):
            with db.transaction(force_rollback=True):
                from psycopg import errors
                db.execute("SET LOCAL ROLE "+role)
                try:
                    with db.transaction():
                        read()
                except errors.InsufficientPrivilege:
                    pass
                else:
                    raise AssertionError("PF106 accessible to "+role)
        unchanged(original)
        with db.transaction(force_rollback=True):
            db.execute("UPDATE public.swl_live_games SET away_runs=away_runs+1 WHERE id=%s",(game,))
            reject("PF106_SCORE_MISMATCH")
        with db.transaction(force_rollback=True):
            db.execute("UPDATE public.swl_live_games SET status='FINAL' WHERE id=%s",(game,))
            reject("PF106_STALE_OR_FINAL")
        with db.transaction(force_rollback=True):
            db.execute("UPDATE swl_private.pf103_before SET prior=jsonb_set(prior,'{inning}','9') WHERE game_id=%s AND version=1",(game,))
            reject("PF106_SNAPSHOT_MISMATCH")
        unchanged(original)
        # Existing authorized Deshacer invalidates the original appeal version.
        assert base.scalar(db,pf.undo,(game,1))["version"]==2
        reject("PF106_STALE_OR_FINAL",version=1)
        reject("PF106_NOT_LATEST_COMPOUND",version=2)
        assert projection.batting(db)=={} and projection.source(db)["pitches"]==[]
        print("PF106_ACTUAL_FLY_RETOUCH_SNAPSHOT_VERSION_ACL_NO_WRITES_OK")

    # Actual mixed hit + tag: RBI assigned to only runner from third.
    # Appealing runner from second removes a run, but not the other runner's RBI.
    with db.transaction(force_rollback=True):
        p104.seed(db,2,3)
        payload=p104.payload(1,{"0":1,"2":4,"3":4},[pf.retirement(1,3,"TAG")],rbi=[3],before=[2,3])
        db.execute("SET LOCAL ROLE authenticated")
        assert p104.call(db,payload,p104.credit(po=1))["version"]==1
        db.execute("RESET ROLE")
        original=p104.snapshot(db)
        delta=read(source=2,base_no=3,kind="MISSED_BASE")
        assert delta["removed_scorer_ids"]==[fixture.runners[1]]
        assert delta["retained_scorer_ids"]==[fixture.runners[2]]
        assert delta["runs_delta"]==-1 and delta["rbi_delta"]==0
        assert delta["removed_rbi_sources"]==[]
        unchanged(original)
        print("PF106_ACTUAL_MIXED_HIT_RUN_RBI_IDENTITY_OK")

    # Conventional event has two runs but only one RBI, without per-run IDs.
    # Do not guess the removed RBI. Do not invalidate SF/VB by guess either.
    with db.transaction(force_rollback=True):
        p104.seed(db,1,3)
        assert pf.call(db,pf.play({"2":4,"3":4},[pf.catch,pf.tag1],rbi=1,sf=True,before=[2,3]))["version"]==1
        baseline=p104.snapshot(db)
        delta=read()
        assert delta["runs_delta"]==-1 and delta["rbi_delta"] is None
        assert delta["requires_scoring_review"] is True and delta["apply_allowed"] is False
        unchanged(baseline)
        print("PF106_ACTUAL_AMBIGUOUS_RBI_FAIL_CLOSED_OK")

def main():
    verify_files()
    if sys.argv[1:]==["--verify-only"]:
        return
    if len(sys.argv)!=2 or not sys.argv[1].isdigit() or not 1<=int(sys.argv[1])<=65535:
        raise SystemExit("usage: ensayo.py PORT (authorized loopback only), or --verify-only")
    p105=import_fixture()
    p104=p105.prior
    pf,base=p105.pf,p105.base
    with base.connect("pf106_isolated") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT host(inet_server_addr())")=="127.0.0.1"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        pf.load(db)
        db.execute(pf.functions["game_pitching"]["definition"])
        p104.p.install(db)
        p104.install(db)
        p105.apply(db,"instalacion.sql")
        before_catalog=catalog(db,base)
        before_rows=p104.snapshot(db)
        apply(db,"instalacion.sql")
        assert catalog(db,base)==before_catalog and p104.snapshot(db)==before_rows
        assert all(base.scalar(db,"SELECT to_regprocedure(%s) IS NOT NULL",(sig,)) for sig in (plan_signature,delta_signature))
        apply(db,"pruebas.sql")
        exercise(db,p105)
        assert p104.snapshot(db)[0]==before_rows[0]
        assert catalog(db,base)==before_catalog
        # Existing feature remains operational, not a replacement SQL engine.
        p105.test_cases(db)
        assert p104.snapshot(db)[0]==before_rows[0]
        # PostgreSQL sequences are deliberately nontransactional. Capture
        # their current values after synthetic plays, before DDL reversal.
        before_revert=p104.snapshot(db)
        apply(db,"reversion.sql")
        assert catalog(db,base)==before_catalog and p104.snapshot(db)==before_revert
        assert all(base.scalar(db,"SELECT to_regprocedure(%s) IS NULL",(sig,)) for sig in (plan_signature,delta_signature))
        print("PF106_ISOLATED_REVERSAL_NO_DATA_OR_CATALOG_DRIFT_OK")

if __name__=="__main__":
    main()
