"""PF102: verificación complementaria de proyecciones archivadas, solo loopback.

No repite la matriz de 36 casos. El motor inferior v53 de anotación sigue siendo
un doble: la definición desplegada no está archivada en el repositorio.
"""
from pathlib import Path
import re
import ensayo as synthetic

folder = Path(__file__).resolve().parent
root = folder.parent
base = synthetic.base
game, manager = synthetic.game, synthetic.manager
batter = synthetic.batter
second = synthetic.runners[0]

def archived(relative, name):
    source = (root / relative).read_text()
    pattern = (r"(?is)create\s+(?:or\s+replace\s+)?function\s+public\."
               + name + r"\s*\([^$]*?\bas\s*(\$\w*\$)(.*?)\1\s*;")
    match = re.search(pattern, source)
    assert match, name
    return re.sub(r"(?i)^create\s+(?:or\s+replace\s+)?function",
                  "CREATE OR REPLACE FUNCTION", match[0])

def batting(db):
    return {r["player_id"]: r for r in base.scalar(
        db, "SELECT public.swl_v53_batting_stats(%s)", (game,))}

def source(db):
    return base.scalar(db,"SELECT public.swl_v59_spectator_box_source(%s)",(game,))

def expect_hit(player, record):
    assert record["player_id"] == player
    assert record["hits"] == record["home_runs"] == record["at_bats"] == record["plate_appearances"] == 1

def main():
    with base.connect("swl_pf102_projection") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        base.setup(db)
        db.execute(synthetic.lower)
        db.execute(synthetic.definition("swl_v56_track_base_players"))
        # The later archived adapter attaches scorer identities and RBI before marking.
        for name in ("swl_v57_attach_scoring_players", "swl_v56_apply_hit"):
            db.execute(archived("15_v57_cierre_reglamentario.sql", name))
        db.execute(archived("37_deshacer_dp/SWL-Deshacer-DP-transaccion-LAB.sql",
                            "swl_v53_batting_stats"))
        original=base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(synthetic.signature,))
        db.execute((folder/"instalacion.sql").read_text(),prepare=False)
        synthetic.seed(db,0,3)
        synthetic.hit(db,4,3)
        first_board=base.board(db)
        first_batting=batting(db)
        expect_hit(batter,first_batting[batter])
        first_source=source(db)
        assert first_source["game"]["away_runs"]==6
        assert first_source["game"]["away_hits"]==1
        first_event=first_source["events"][0]["event_data"]
        assert first_event["rbi"]==4
        assert set(first_event["scoring_player_ids"])==set([batter,*synthetic.runners])
        assert len(first_source["pitches"])==1 and first_source["pitches"][0]["hits"]==1

        # The second hit is a solo HR in the same half; undo must not erase the grand slam.
        base.scalar(db,"SELECT public.swl_v56_apply_hit(%s,1,%s,4,NULL,NULL,NULL)",(game,second))
        second_batting=batting(db)
        expect_hit(batter,second_batting[batter])
        expect_hit(second,second_batting[second])
        second_source=source(db)
        assert second_source["game"]["away_runs"]==7
        assert second_source["game"]["away_hits"]==2
        assert second_source["events"][1]["event_data"]["rbi"]==1
        assert second_source["events"][1]["event_data"]["scoring_player_ids"]==[second]
        assert sum(p["hits"] for p in second_source["pitches"])==2
        result=base.scalar(db,synthetic.undo,(game,2))
        assert result["version"]==3
        assert base.board(db)==first_board
        assert batting(db)==first_batting
        restored=source(db)
        assert restored["game"]["version"]==3
        assert restored["game"]["away_runs"]==6 and restored["game"]["away_hits"]==1
        assert restored["pitches"]==first_source["pitches"]
        assert len(restored["events"])==3
        assert restored["events"][0]==first_source["events"][0]
        assert restored["events"][1]==second_source["events"][1]
        assert restored["events"][2]["event_type"]=="UNDO_OUT"
        assert restored["events"][2]["event_data"]["reverts_version"]==2
        # Match the game's version-based filter; raw Box Score source intentionally retains audit.
        reversed_versions={e["event_data"]["reverts_version"] for e in restored["events"]
                           if e["event_type"]=="UNDO_OUT"}
        effective=[e for e in restored["events"] if e["event_type"]!="UNDO_OUT"
                   and e["version"] not in reversed_versions]
        assert sum(e["event_data"].get("rbi",0) for e in effective)==4
        assert len([e for e in effective if e["event_type"]=="HIT"])==1
        assert db.execute("SELECT count(*) FROM public.swl_game_events WHERE game_id=%s",(game,)).fetchone()[0]==3
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(synthetic.signature,))==original
        assert batting(db)==first_batting
        assert base.board(db)==first_board
        print("PF102_PROYECCIONES_ARCHIVADAS_OK: grand slam conservado; HR posterior anulado; RBI, CA, H, AB, PA y crédito H cotejados. v53 inferior sintético.")

if __name__=="__main__":
    main()
