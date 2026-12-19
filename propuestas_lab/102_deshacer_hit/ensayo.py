"""PF102, ensayo NO ejecutado. Requiere autorización de ensayo aislado.

Uso: python ensayo.py PUERTO; base swl_v59_isolated vacía en 127.0.0.1.
Reutiliza el esquema sintético 55. Wrapper, track y acumulación archivados;
la RPC inferior v53 de hit es un doble de prueba (no certifica reglas de v53).
"""
from concurrent.futures import ThreadPoolExecutor
import importlib.util
from pathlib import Path
import re
import sys
import time

folder = Path(__file__).resolve().parent
root = folder.parent
spec = importlib.util.spec_from_file_location("base55", root / "55_v59_deshacer_cancelacion/ensayo.py")
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)
game, manager, away = base.game, base.manager, base.away
batter = "30000000-0000-0000-0000-000000000003"
pitcher = "30000000-0000-0000-0000-000000000001"
runners = ["30000000-0000-0000-0000-000000000004",
           "60000000-0000-0000-0000-000000000001",
           "60000000-0000-0000-0000-000000000002"]
undo = "SELECT public.swl_v59_undo_last_hit(%s,%s)"
apply = "SELECT public.swl_v56_apply_hit(%s,0,%s,%s,%s,%s,%s)"
signature = "public.swl_v56_apply_hit(uuid,bigint,uuid,integer,integer,integer,integer)"
archive = (root / "09_jugadas_especiales.sql").read_text()

def definition(name):
    match = re.search(r"(?is)create\s+(?:or\s+replace\s+)?function\s+public\." + name
                      + r"\s*\([^$]*?\bas\s*(\$\w*\$)(.*?)\1\s*;", archive)
    assert match, name
    return re.sub(r"(?i)^create\s+(?:or\s+replace\s+)?function", "CREATE OR REPLACE FUNCTION", match[0])

# Only the unavailable lower v53 hit operation is simulated. The real archived
# wrapper calls the real archived track, accumulation, and closure on the fixture.
lower = """
CREATE FUNCTION public.swl_v53_apply_hit_for_player(
  p_game_id uuid,p_expected_version bigint,p_batter_id uuid,p_batter_base integer,
  p_first_to integer,p_second_to integer,p_third_to integer
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $stub$
DECLARE
 g public.swl_live_games%ROWTYPE;
 targets integer[]:=array[p_batter_base,p_first_to,p_second_to,p_third_to];
 runs integer;
 cnt integer;
 innings jsonb;
BEGIN
 g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 SELECT count(*) INTO runs FROM unnest(targets) x WHERE x=0 OR x=4;
 SELECT jsonb_array_length(lineup) INTO cnt FROM public.swl_game_lineups
 WHERE game_id=g.id AND team_id=g.away_team_id;
 innings:=public.swl_v56_add_inning_runs(g.away_innings,g.inning,runs);
 UPDATE public.swl_live_games SET version=g.version+1,balls=0,strikes=0,
   away_hits=away_hits+1,away_runs=away_runs+runs,away_innings=innings,
   bases_state=jsonb_build_object('first',coalesce(1=ANY(targets),false),
       'second',coalesce(2=ANY(targets),false),'third',coalesce(3=ANY(targets),false))
 WHERE id=g.id;
 UPDATE public.swl_game_batting_turns SET next_order=CASE WHEN next_order=cnt THEN 1 ELSE next_order+1 END
 WHERE game_id=g.id AND team_id=g.away_team_id;
 INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
 VALUES(g.id,g.version+1,auth.uid(),g.away_team_id,g.inning,g.is_top,'HIT',
   jsonb_build_object('batter_base',p_batter_base,'batter_id',p_batter_id,'runs',runs,'rbi',runs));
 RETURN jsonb_build_object('version',g.version+1);
END
$stub$;
"""

def seed(db, outs=0, occupied=0, cursor=1):
    db.execute("""
      INSERT INTO public.players(id,first_name,last_name)
      SELECT ('60000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid,'Fixture',n::text
      FROM generate_series(1,7) n;
      UPDATE public.swl_game_lineups SET lineup=(
        SELECT jsonb_agg(jsonb_build_object('player_id',id) ORDER BY id)
        FROM public.players WHERE id IN (
          '30000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000004'
        ) OR id::text LIKE '60000000-%')
      WHERE team_id='10000000-0000-0000-0000-000000000002';
      UPDATE public.swl_game_lineups SET pitcher_id='30000000-0000-0000-0000-000000000001'
      WHERE team_id='10000000-0000-0000-0000-000000000001';
    """)
    players = [runners[i] if i < occupied else None for i in range(3)]
    db.execute("""UPDATE public.swl_live_games SET outs=%s,balls=2,strikes=1,
      away_runs=2,away_innings='[2]',swl_base_players=%s::uuid[],
      bases_state=jsonb_build_object('first',%s,'second',%s,'third',%s)
      WHERE id=%s""", (outs,players,occupied>=1,occupied>=2,occupied==3,game))
    db.execute("INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order) VALUES(%s,%s,%s)",
               (game,away,cursor))
    if occupied:
        db.execute("""INSERT INTO public.swl_v56_runner_identity(
          game_id,game_version,first_player_id,second_player_id,third_player_id)
          VALUES(%s,0,%s,%s,%s)""",(game,*players))
    base.actor(db,manager)
    return base.board(db)

def state(db):
    return base.scalar(db,"SELECT to_jsonb(r)-'game_version' FROM public.swl_v56_runner_identity r WHERE game_id=%s",(game,)) if base.scalar(db,"SELECT EXISTS(SELECT FROM public.swl_v56_runner_identity WHERE game_id=%s)",(game,)) else None

def hit(db, hit_base, occupied):
    moves = [0 if i >= occupied else (0 if hit_base+i+1>=4 else hit_base+i+1) for i in range(3)]
    moves = [moves[i] if i<occupied else None for i in range(3)]
    base.scalar(db,apply,(game,batter,hit_base,*moves))
    assert base.scalar(db,"SELECT event_data->'hit_undo_available' FROM public.swl_game_events WHERE game_id=%s AND version=1",(game,)) is True
    assert base.scalar(db,"SELECT count(*) FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1 AND hits=1",(game,)) == 1

def verify_restore(db, before, identity, cursor):
    assert base.board(db)==before
    assert state(db)==identity
    assert base.scalar(db,"SELECT next_order FROM public.swl_game_batting_turns WHERE game_id=%s AND team_id=%s",(game,away))==cursor
    assert base.scalar(db,"SELECT count(*) FROM public.swl_v56_pitching_events WHERE game_id=%s",(game,))==0
    assert base.scalar(db,"SELECT count(*) FROM public.swl_game_events WHERE game_id=%s AND event_type='HIT'",(game,))==1
    assert base.scalar(db,"SELECT event_data->>'reverts_version' FROM public.swl_game_events WHERE game_id=%s AND version=2 AND event_type='UNDO_OUT'",(game,))=="1"

def main():
    with base.connect("swl_pf102_fixture") as db:
        assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
        assert base.scalar(db,"SHOW server_version_num")=="170011"
        assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
        base.setup(db)
        db.execute(lower)
        db.execute(definition("swl_v56_track_base_players"))
        db.execute(definition("swl_v56_apply_hit"))
        original=base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(signature,))
        install=(folder/"instalacion.sql").read_text()
        assert install.endswith("COMMIT;\n")
        db.execute(install.removesuffix("COMMIT;\n")+"ROLLBACK;",prepare=False)
        assert base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(signature,))==original
        assert base.scalar(db,"SELECT to_regclass('swl_private.pf102_hit_before') IS NULL")
        db.execute(install,prepare=False)
        assert base.scalar(db,"""SELECT
          NOT has_table_privilege('anon','swl_private.pf102_hit_before','SELECT')
          AND NOT has_table_privilege('authenticated','swl_private.pf102_hit_before','SELECT')
          AND NOT has_table_privilege('service_role','swl_private.pf102_hit_before','SELECT')
          AND NOT has_function_privilege('anon','public.swl_v59_undo_last_hit(uuid,bigint)','EXECUTE')
          AND has_function_privilege('authenticated','public.swl_v59_undo_last_hit(uuid,bigint)','EXECUTE')""")
        for hit_base in (1,2,3,4):
            for occupied in (0,1,3):
                for outs in (0,1,2):
                    with db.transaction(force_rollback=True):
                        before=seed(db,outs,occupied)
                        identity=state(db)
                        hit(db,hit_base,occupied)
                        base.reject(db,"HIT_UNDO_STATE_CHANGED",undo,(game,0))
                        base.actor(db,base.opponent)
                        base.reject(db,"HIT_UNDO_NOT_ALLOWED",undo,(game,1))
                        base.actor(db,manager)
                        with db.transaction(force_rollback=True):
                            db.execute("UPDATE public.team_admins SET revoked_at=now() WHERE team_id=%s",(away,))
                            base.reject(db,"HIT_UNDO_NOT_ALLOWED",undo,(game,1))
                        with db.transaction(force_rollback=True):
                            db.execute("UPDATE public.swl_live_games SET swl_cancel_requested_by=%s WHERE id=%s",(manager,game))
                            base.reject(db,"HIT_UNDO_STATE_CHANGED",undo,(game,1))
                        with db.transaction(force_rollback=True):
                            db.execute("DELETE FROM swl_private.pf102_hit_before WHERE game_id=%s",(game,))
                            base.reject(db,"HIT_UNDO_SNAPSHOT_UNAVAILABLE",undo,(game,1))
                        db.execute("SET LOCAL ROLE authenticated")
                        assert base.scalar(db,undo,(game,1))["version"]==2
                        db.execute("RESET ROLE")
                        verify_restore(db,before,identity,1)
                        base.reject(db,"HIT_UNDO_EVENT_UNAVAILABLE",undo,(game,2))
        # Two sessions: the second must lose on the version after the row lock.
        before=seed(db,0,3)
        identity=state(db)
        hit(db,1,3)
        def competing():
            with base.connect("swl_pf102_rival") as rival:
                base.actor(rival,manager)
                base.reject(rival,"HIT_UNDO_STATE_CHANGED",undo,(game,1))
        with ThreadPoolExecutor(max_workers=1) as pool:
            with db.transaction():
                base.scalar(db,undo,(game,1))
                future=pool.submit(competing)
                for _ in range(100):
                    db.execute("SELECT pg_stat_clear_snapshot()")
                    if base.scalar(db,"SELECT EXISTS(SELECT FROM pg_stat_activity WHERE application_name='swl_pf102_rival' AND wait_event_type='Lock')"):
                        break
                    time.sleep(.04)
                else:
                    raise AssertionError("No se observó bloqueo de la segunda solicitud")
            future.result(timeout=10)
        verify_restore(db,before,identity,1)
        db.execute((folder/"reversion.sql").read_text(),prepare=False)
        assert base.scalar(db,"SELECT pg_get_functiondef(%s::regprocedure)",(signature,))==original
        assert base.scalar(db,"SELECT to_regprocedure('public.swl_v59_undo_last_hit(uuid,bigint)') IS NULL")
        assert base.scalar(db,"SELECT count(*) FROM swl_private.pf102_hit_before WHERE game_id=%s",(game,))==1
        verify_restore(db,before,identity,1)
        print("PF102: contrato de reversión sintético aprobado; motor inferior v53 real y proyecciones oficiales no certificados")

if __name__=="__main__":
    main()
