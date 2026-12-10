"""Cobertura en motor PostgreSQL desechable, después de 67, 76 y 79."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parent
prior = root.parent / '79_pf_asistencia_error'
base = subprocess.check_output([sys.executable, prior / 'ensayo_integrado.py'], text=True)
boundary = 'BEGIN;\nDO $batted$'
assert base.count(boundary) == 1
fixture = base.split(boundary, 1)[0]
error = subprocess.check_output([sys.executable, prior / 'ensayo.py'], text=True)
start = error.index('DO $test$')
end = error.index('$test$;', start) + len('$test$;')
print(fixture)
print((root / 'instalacion.sql').read_text())
print(error[start:end].replace("'p_batter_base',1);",
    "'p_batter_base',1,'swl_fielding_reviewed',true);"))
print("""
DO $coverage$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.v59_fielding_event WHERE credits @>
      '[{"reviewed":true,"assist":true},{"reviewed":true,"errors":1}]') THEN
    RAISE EXCEPTION 'Falta cobertura privada validada';
  END IF;
  PERFORM set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000001',true);
  UPDATE public.swl_live_games SET status='OFFICIAL', inning=7, is_top=true, outs=0 WHERE id=game;
  IF NOT (public.swl_v59_event_fielding(game,1) @>
      '{"1":[{"reviewed_credit_count":2,"official_team_outs":18}]}') THEN
    RAISE EXCEPTION 'Falta evidencia proyectada';
  END IF;
END;
$coverage$;
""")
print((root / 'reversion.sql').read_text())
print("""
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.v59_fielding_event WHERE credits @> '[{"reviewed":true}]')
    OR strpos(pg_get_functiondef('swl_private.v59_visible_fielding(bigint,uuid)'::regprocedure),
      'official_team_outs') > 0 THEN
    RAISE EXCEPTION 'Reversión no conservó créditos o no retiró la proyección';
  END IF;
END $$;
SELECT 'SWL_PF15_COVERAGE_VERIFIED';
""")
