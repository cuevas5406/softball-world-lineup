"""Supplemental synthetic verification: exact authorized SQL, no network except loopback."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import time
from psycopg.types.json import Jsonb
import importlib.util

folder=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("pf103_ensayo",folder/"ensayo.py")
pf=importlib.util.module_from_spec(spec)
spec.loader.exec_module(pf)
base,fixture,projection=pf.base,pf.fixture,pf.projection
game,manager,batter=pf.game,pf.manager,pf.batter
first_base="30000000-0000-0000-0000-000000000002"
second_base="70000000-0000-0000-0000-000000000001"
home="10000000-0000-0000-0000-000000000001"
def install(db):
    db.execute((folder/"instalacion.sql").read_text(),prepare=False)
def revert(db):
    db.execute((folder/"reversion.sql").read_text(),prepare=False)
def set_official(db):
    db.execute("UPDATE public.swl_live_games SET status='OFFICIAL' WHERE id=%s",(game,))
def official_batting(db):
    return {str(row[0]):row[1:] for row in db.execute(
      "SELECT player_id,ab,h,rbi,sf,r FROM swl_private.game_batting(%s,NULL)",(game,)).fetchall()}

def fielding_case(db):
    with db.transaction(force_rollback=True):
        board=fixture.seed(db,0,1)
        db.execute("INSERT INTO public.players(id,first_name,last_name) VALUES(%s,'Defensa','2B')",(second_base,))
        db.execute("UPDATE public.swl_game_lineups SET defensive_positions=defensive_positions||jsonb_build_object(%s::text,'2B') WHERE game_id=%s AND team_id=%s",(second_base,game,home))
        credit=[dict(player_id=first_base,position="1B",putouts=1,assist=True,errors=0),
                dict(player_id=second_base,position="2B",putouts=1,assist=True,errors=0)]
        data=pf.play({},[pf.f1,pf.b0]).obj
        data.update(swl_fielding_reviewed=True,swl_fielding_route=["1B","2B","1B"])
        # Non-active player and excess putouts are rejected atomically.
        invalid=[dict(credit[0],player_id=batter),credit[1]]
        base.reject(db,"SWL_V59_FIELDER_NOT_ACTIVE",pf.record,(game,0,batter,Jsonb(data),Jsonb(invalid)))
        excessive=[dict(credit[0],putouts=2),credit[1]]
        base.reject(db,"SWL_V59_FIELDING_EVENT_MISMATCH",pf.record,(game,0,batter,Jsonb(data),Jsonb(excessive)))
        assert base.board(db)==board
        db.execute("SET LOCAL ROLE authenticated")
        assert pf.call(db,Jsonb(data),credits=credit)["version"]==1
        db.execute("RESET ROLE")
        event=projection.source(db)["events"][0]["event_data"]
        assert event["swl_fielding_route"]==["1B","2B","1B"]
        assert sum(x["putouts"] for x in event["fielding_credits"])==2
        assert sum(x["assist"] for x in event["fielding_credits"])==2
        assert all(x["reviewed"] for x in event["fielding_credits"])
        assert event["play_kind"]=="DOUBLE_PLAY"
        set_official(db)
        assert official_batting(db)[batter][:4]==(1,0,0,0)
        db.execute("UPDATE public.swl_live_games SET status='IN_PROGRESS' WHERE id=%s",(game,))
        assert base.scalar(db,pf.undo,(game,1))["version"]==2
        assert base.board(db)==board
        assert base.scalar(db,"SELECT public.swl_v59_event_fielding(%s,2)",(game,))=={}
        assert base.scalar(db,"SELECT count(*) FROM swl_private.v59_fielding_event f JOIN public.swl_game_events e ON e.id=f.event_id WHERE e.game_id=%s AND e.version=1",(game,))==1
        set_official(db)
        assert official_batting(db)=={}
    print("PF103_FIELDING_343_OFFICIAL_UNDO_OK")

def official_runs(db):
    with db.transaction(force_rollback=True):
        fixture.seed(db,0,3)
        db.execute("UPDATE public.swl_live_games SET away_runs=0,away_innings='[0]' WHERE id=%s",(game,))
        assert pf.call(db,pf.play({"0":1,"1":2,"3":4},[pf.f2],rbi=1))["version"]==1
        set_official(db)
        records=official_batting(db)
        assert records[batter]==(1,0,1,0,0),records
        assert records[fixture.runners[2]][-1]==1,records
        pitching=base.scalar(db,"SELECT jsonb_build_array(outs,h,bb,k) FROM swl_private.game_pitching(%s,NULL)",(game,))
        assert pitching==[1,0,0,0],pitching
    with db.transaction(force_rollback=True):
        fixture.seed(db,1,3)
        db.execute("UPDATE public.swl_live_games SET away_runs=0,away_innings='[0]' WHERE id=%s",(game,))
        assert pf.call(db,pf.play({"2":3,"3":4},[pf.catch,pf.tag1],rbi=1,sf=True,before=[3]))["version"]==1
        set_official(db)
        assert official_batting(db)[batter]==(0,0,1,1,0)
        assert official_batting(db)[fixture.runners[2]][-1]==1
    print("PF103_OFFICIAL_FC_RBI_SF_IP_OK")

def concurrent(db):
    board=fixture.seed(db,0,1)
    payload=pf.play({"0":1},[pf.f1])
    def rival():
        with base.connect("pf103_rival") as other:
            base.actor(other,manager)
            base.reject(other,"El partido o la versión cambió antes de anotar.",pf.record,
                        (game,0,batter,payload,Jsonb([])))
    with ThreadPoolExecutor(max_workers=1) as pool:
        with db.transaction():
            assert pf.call(db,payload)["version"]==1
            future=pool.submit(rival)
            for _ in range(100):
                db.execute("SELECT pg_stat_clear_snapshot()")
                if base.scalar(db,"SELECT EXISTS(SELECT FROM pg_stat_activity WHERE application_name='pf103_rival' AND wait_event_type='Lock')"):
                    break
                time.sleep(.04)
            else: raise AssertionError("No se observó el bloqueo de versión")
        future.result(timeout=10)
    assert base.scalar(db,"SELECT count(*) FROM public.swl_game_events WHERE game_id=%s AND event_type='COMPOUND_OUT'",(game,))==1
    assert base.scalar(db,pf.undo,(game,1))["version"]==2
    assert base.board(db)==board
    # History remains after undo; reversal must refuse to drop its projection.
    sql=(folder/"reversion.sql").read_text()
    guard=sql[sql.index("DO $guard$"):sql.index("END $guard$;")+len("END $guard$;")]
    base.reject(db,"PF103_REVERSION_REQUIRES_DATA_PRESERVING_MIGRATION",guard,None)
    print("PF103_CONCURRENCY_ONE_EVENT_UNDO_REVERSION_GUARD_OK")

def main():
    with base.connect("swl_pf103_ampliado") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        pf.load(db)
        pitching=pf.functions["game_pitching"]
        db.execute(pitching["definition"])
        assert base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",(pitching["signature"],))==pitching["body_md5"]
        install(db)
        fielding_case(db)
        official_runs(db)
        revert(db)
        assert base.scalar(db,"SELECT to_regclass('swl_private.pf103_before') IS NULL")
        install(db)
        concurrent(db)
        # Only synthetic data remains; the disposable container is destroyed.
        print("PF103_COMPLEMENTARY_OK")
if __name__=="__main__":
    main()
