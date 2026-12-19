"""PF102: reproduce the LAB hit engine using catalog definitions, on loopback only.

No source or data access to LAB occurs here. Existing proposal 102 is unchanged.
Synthetic schema/players; exact captured function bodies. Other LAB triggers and
notification infrastructure are not represented by this compact fixture.
"""
import json
from pathlib import Path
import ensayo as fixture
import ensayo_proyecciones as projection

folder=Path(__file__).resolve().parent
base=fixture.base
game,manager=fixture.game,fixture.manager
snapshot=json.loads((folder/"motor_lab_metadatos.json").read_text())
functions={r["function_name"]:r for r in snapshot["functions"]}
load_order=(
    "swl_v53_inning_delta","swl_v56_base_occupancy","swl_v56_validate_base_players",
    "swl_v56_lock_batting_turn","swl_v56_accumulate_pitching","swl_v56_close_after_play",
    "swl_v56_sync_runner_identity_version","swl_v53_apply_hit","swl_v53_apply_hit_for_player",
    "swl_v56_track_base_players","swl_v57_attach_scoring_players",
    "swl_v56_apply_hit","swl_v53_batting_stats","v59_visible_fielding",
    "v59_fan_can_list","swl_v59_spectator_box_source")

def load_motor(db):
    # Only empty supporting consent tables are needed by the captured public source.
    db.execute("""
      CREATE TABLE IF NOT EXISTS swl_private.v59_fan_adult_authorization(
        player_id uuid PRIMARY KEY, revoked_at timestamptz);
      CREATE TABLE IF NOT EXISTS swl_private.pf_lab_synthetic_player(
        player_id uuid PRIMARY KEY, swl_code text);
    """)
    for name in load_order:
        item=functions[name]
        db.execute(item["definition"])
        # Verify actual installed prosrc, not just the archived string.
        digest=base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",
                           (item["signature"],))
        assert digest==item["body_md5"], (name,digest,item["body_md5"])
    print("PF102_MOTOR_16_HUELLAS_OK")

def main():
    with base.connect("swl_pf102_real_motor") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        base.setup(db)
        load_motor(db)
        original=base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(fixture.signature,))
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        for hit_base in (1,2,3,4):
            for occupied in (0,1,3):
                for outs in (0,1,2):
                    with db.transaction(force_rollback=True):
                        before=fixture.seed(db,outs,occupied)
                        identity=fixture.state(db)
                        fixture.hit(db,hit_base,occupied)
                        rows=projection.batting(db)
                        batter=rows[fixture.batter]
                        kinds=("singles","doubles","triples","home_runs")
                        assert batter["hits"]==batter[kinds[hit_base-1]]==batter["at_bats"]==1
                        assert batter["plate_appearances"]==1
                        public=projection.source(db)
                        assert public["game"]["away_hits"]==1
                        assert public["pitches"][0]["hits"]==1
                        assert base.scalar(db,fixture.undo,(game,1))["version"]==2
                        fixture.verify_restore(db,before,identity,1)
                        assert projection.batting(db)=={}
                        assert projection.source(db)["pitches"]==[]
        print("PF102_MOTOR_REAL_36_OK")
        # Cursor absent: restore absence, not a fabricated turn; next hit initializes again.
        with db.transaction(force_rollback=True):
            before=fixture.seed(db,0,0)
            db.execute("DELETE FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s",(game,fixture.away))
            result=base.scalar(db,fixture.apply,(game,fixture.batter,1,None,None,None))
            assert result["version"]==1
            assert base.scalar(db,"SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s",(game,fixture.away))==2
            assert base.scalar(db,"SELECT event_data->'hit_undo_available' FROM public.swl_game_events WHERE game_id=%s AND version=1",(game,)) is True
            assert base.scalar(db,fixture.undo,(game,1))["version"]==2
            assert base.board(db)==before
            assert not base.scalar(db,"SELECT EXISTS(SELECT FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s)",(game,fixture.away))
            assert projection.batting(db)=={}
            assert projection.source(db)["pitches"]==[]
            assert base.scalar(db,"SELECT public.swl_v56_apply_hit(%s,2,%s,1,NULL,NULL,NULL)",(game,fixture.batter))["version"]==3
            assert base.scalar(db,fixture.undo,(game,3))["version"]==4
            assert base.board(db)==before
            assert not base.scalar(db,"SELECT EXISTS(SELECT FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s)",(game,fixture.away))
        print("PF102_CURSOR_INICIAL_RESTITUIDO")
        # Existing last batting order wraps to first, then undo restores last.
        with db.transaction(force_rollback=True):
            before=fixture.seed(db,0,0,cursor=9)
            last=base.scalar(db,"SELECT lineup->8->>'player_id' FROM public.swl_game_lineups WHERE game_id=%s AND team_id=%s",(game,fixture.away))
            assert base.scalar(db,fixture.apply,(game,last,1,None,None,None))["version"]==1
            assert base.scalar(db,"SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s",(game,fixture.away))==1
            assert base.scalar(db,fixture.undo,(game,1))["version"]==2
            fixture.verify_restore(db,before,None,9)
        print("PF102_CURSOR_VUELTA_OK")
        # Test two real hits; undo must preserve historical production and RBI.
        fixture.seed(db,0,3)
        fixture.hit(db,4,3)
        before=base.board(db)
        batting_before=projection.batting(db)
        source_before=projection.source(db)
        assert source_before["events"][0]["event_data"]["rbi"]==4
        base.scalar(db,"SELECT public.swl_v56_apply_hit(%s,1,%s,4,NULL,NULL,NULL)",(game,fixture.runners[0]))
        assert projection.source(db)["game"]["away_runs"]==7
        assert base.scalar(db,fixture.undo,(game,2))["version"]==3
        assert base.board(db)==before
        assert projection.batting(db)==batting_before
        restored=projection.source(db)
        assert restored["pitches"]==source_before["pitches"]
        assert restored["events"][2]["event_data"]["reverts_version"]==2
        effective=[e for e in restored["events"] if e["version"]==1]
        assert effective[0]["event_data"]["rbi"]==4
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(fixture.signature,))==original
        assert base.board(db)==before
        assert projection.batting(db)==batting_before
        print("PF102_MOTOR_REAL_PROYECCIONES_OK; esquema sintético, cursor inicial restaurado")

if __name__=="__main__":
    main()
