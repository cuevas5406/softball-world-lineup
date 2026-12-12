"""Loopback PostgreSQL 17.11. Uses archived bodies and synthetic terminal events."""
from pathlib import Path
import re

folder = Path(__file__).resolve().parent
root = folder.parent
fixture = root / "85_pf11_fichas_sinteticas/ensayo.py"
source = fixture.read_text()
boundary = '    conn.execute("""\n      CREATE FUNCTION public.swl_push_dispatch_tick()'
assert source.count(boundary) == 1
ns = {"__file__": str(fixture)}
exec(compile(source.split(boundary, 1)[0], str(fixture), "exec"), ns)
base = ns["base"]
pitcher = "30000000-0000-0000-0000-000000000001"

with base.connect() as db:
    archived = next(root.glob("83_*/fixture_motor.sql")).read_text()
    motor = next(root.glob("54_*/motor_lab.sql")).read_text()
    defense = next(root.glob("39_*/SWL-Estabilizacion-transaccion-LAB.sql")).read_text()
    db.execute("SET check_function_bodies=false")
    for name, text in (("swl_v56_record_plate_action", archived),
                       ("swl_v56_special_play", motor),
                       ("swl_v57_batted_ball", motor),
                       ("swl_v57_defensive_error", defense)):
        db.execute(f"DROP FUNCTION IF EXISTS public.{name}(uuid,bigint,text,uuid"
                   + ("" if name.endswith("plate_action") else ",jsonb") + ")")
        sql = re.search(r"CREATE (?:OR REPLACE )?FUNCTION public\." + name +
                        r"\([\s\S]+?AS (\$[A-Za-z_]+\$)[\s\S]+?\1;", text)
        assert sql is not None
        db.execute(sql.group())
    db.execute("SET check_function_bodies=true")
    db.execute(next(root.glob("88_*/instalacion.sql")).read_text())
    db.execute((folder / "instalacion.sql").read_text())
    for kind, outs, hits, strikeouts in (
        ("RUNNER_OUT",1,0,0), ("SACRIFICE_FLY",1,0,0), ("HIT",1,1,0),
        ("ERROR",2,0,0), ("STRIKE",1,0,1),
    ):
        with db.transaction(force_rollback=True):
            base.actor(db,base.manager)
            db.execute("UPDATE public.swl_live_games SET outs=%s WHERE id=%s", (3-outs,base.game))
            before=base.board(db)
            db.execute("SELECT swl_private.pf89_capture(g) FROM public.swl_live_games g WHERE g.id=%s", (base.game,))
            db.execute("UPDATE public.swl_live_games SET version=1,is_top=false,outs=0,away_hits=%s,home_errors=%s WHERE id=%s",
                       (hits,int(kind=="ERROR"),base.game))
            db.execute("""INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
                VALUES(%s,1,%s,%s,1,true,%s,jsonb_build_object('outs_added',%s::int,'plate_appearance_completed',true))""",
                (base.game,base.manager,base.away,kind,outs))
            result=base.scalar(db,"SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=1",(base.game,))
            assert result["third_out_undo_available"]
            db.execute("""INSERT INTO public.swl_v56_pitching_events
                 (game_id,version,pitcher_id,outs,hits,walks,strikes_out)
                 VALUES(%s,1,%s,%s,%s,0,%s)""", (base.game,pitcher,outs,hits,strikeouts))
            assert base.scalar(db,base.undo_sql,(base.game,1))["version"]==2
            assert base.board(db)==before
    db.execute((folder / "reversion.sql").read_text())
    assert base.scalar(db,"SELECT to_regprocedure('swl_private.pf89_mark()') IS NULL")
    db.execute(next(root.glob("88_*/reversion.sql")).read_text())
    print("OK 89: cinco variantes, marcador, auditoría y reversión 89 → 88")
