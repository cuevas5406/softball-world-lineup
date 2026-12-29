"""Test exact archived LAB function with synthetic fixture; no LAB connection."""
from pathlib import Path
import sys, json
from psycopg.types.json import Jsonb
folder=Path(__file__).resolve().parent
sys.path.insert(0,str(folder.parent/'102_deshacer_hit'))
import ensayo_motor_real as archived
base,fixture,projection=archived.base,archived.fixture,archived.projection
meta=json.loads((folder.parent/'103_motor_jugadas_compuestas/motor_lab_metadatos.json').read_text())
definition=next(r for r in meta['functions'] if r['function_name']=='swl_v57_batted_ball')
sql="SELECT public.swl_v57_batted_ball(%s,0,'HIT_WITH_OUT',%s,%s)"
def scenario(db,outs=0):
    fixture.seed(db,outs,3)
    db.execute("UPDATE public.swl_live_games SET swl_base_players[2]=NULL,bases_state=jsonb_set(bases_state,'{second}','false') WHERE id=%s",(fixture.game,))
    db.execute("UPDATE public.swl_v56_runner_identity SET second_player_id=NULL WHERE game_id=%s",(fixture.game,))
    return (fixture.game,fixture.batter,Jsonb(dict(p_batter_id=fixture.batter,p_batter_base=1,p_first_to=-2,p_second_to=None,p_third_to=3)))
with base.connect("swl_hit_out_hold_third") as db:
    assert base.scalar(db,"SELECT current_database()")=="swl_v59_isolated"
    assert base.scalar(db,"SHOW server_version_num")=="170011"
    assert base.scalar(db,"SELECT to_regclass('public.swl_live_games') IS NULL")
    base.setup(db)
    archived.load_motor(db)
    # Original terminal-out capture dependencies omitted from PF102 fixture.
    create=(folder.parent/'88_pf13_tercer_out/instalacion.sql').read_text()
    db.execute(create[create.index("CREATE TABLE IF NOT EXISTS"):create.index("CREATE FUNCTION swl_private.pf88_restore_third_out")],prepare=False)
    for name in ('pf89_capture','pf89_mark'):
        dep=next(r for r in meta['functions'] if r['function_name']==name)
        db.execute(dep['definition'])
        assert base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",(dep['signature'],))==dep['body_md5']
    db.execute("CREATE TRIGGER swl_pf89_mark BEFORE INSERT ON public.swl_game_events FOR EACH ROW WHEN (NEW.event_type::text IN ('ERROR','HIT','RUNNER_OUT','SACRIFICE_FLY','STRIKE')) EXECUTE FUNCTION swl_private.pf89_mark()")
    db.execute(definition['definition'])
    db.execute("REVOKE ALL ON FUNCTION public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb) FROM PUBLIC,anon")
    db.execute("GRANT EXECUTE ON FUNCTION public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb) TO authenticated,service_role")
    with db.transaction(force_rollback=True):
        args=scenario(db)
        base.reject(db,"INVALID_RUNNER_DESTINATION",sql,args)
    db.execute((folder/'instalacion.sql').read_text(),prepare=False)
    for outs in [0,1,2]:
        with db.transaction(force_rollback=True):
            args=scenario(db,outs)
            db.execute("SET LOCAL ROLE authenticated")
            result=base.scalar(db,sql,args)
            db.execute("RESET ROLE")
            assert result['runs']==0 and result['outs_added']==1 and result['version']==1
            assert result['third_out']==(outs==2)
            assert result['bases']==dict(first=outs!=2,second=False,third=outs!=2)
            e=base.scalar(db,"SELECT event_data FROM public.swl_game_events WHERE game_id=%s AND version=1",(fixture.game,))
            assert e['third_to']==3 and e['batter_base']==1
            if outs==2: assert e['third_out_undo_available'] is True
            assert base.scalar(db,"SELECT jsonb_build_array(outs,hits) FROM public.swl_v56_pitching_events WHERE game_id=%s AND version=1",(fixture.game,))==[1,1]
            assert projection.batting(db)[fixture.batter]['hits']==1
    db.execute((folder/'reversion.sql').read_text(),prepare=False)
    assert base.scalar(db,"SELECT md5(prosrc) FROM pg_proc WHERE oid=%s::regprocedure",(definition['signature'],))==definition['body_md5']
print("SWL_HIT_OUT_HOLD_THIRD_ISOLATED_OK")
