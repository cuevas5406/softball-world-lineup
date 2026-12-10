"""Ensamblar convivencia de 67, 76 y 79 sobre el motor 54 desechable."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parent
proposals = root.parent
sf = proposals / '76_pf_defensa_sf'
strike = proposals / '67_pf_ponche'


def generated(path):
    return subprocess.check_output([sys.executable, path], text=True)


def fixture_case(text, marker):
    start = text.index(marker)
    end = text.index(marker.replace('DO ', ''), start + len(marker))
    return text[start:text.index(';', end) + 1]


error_test = generated(root / 'ensayo.py')
sf_test = generated(sf / 'ensayo.py')
install = (root / 'instalacion.sql').read_text()
fixture, found, _ = error_test.partition(install)
assert found
print(fixture)
for proposal in (strike, sf, root):
    print((proposal / 'instalacion.sql').read_text())
for sql in (
    fixture_case(sf_test, 'DO $batted$'),
    fixture_case(error_test, 'DO $test$'),
):
    print('BEGIN;')
    print(sql)
    print('ROLLBACK;')
print("""
DO $catcher$
DECLARE
  game uuid := '40000000-0000-0000-0000-000000000001';
  defender uuid := '30000000-0000-0000-0000-000000000002';
  event bigint;
BEGIN
  UPDATE public.swl_game_lineups
  SET defensive_positions=jsonb_build_object(defender::text,'C')
  WHERE game_id=game AND team_id='10000000-0000-0000-0000-000000000001';
  INSERT INTO public.swl_game_events(game_id,version,actor_id,batting_team_id,inning,is_top,event_type,event_data)
  VALUES(game,1,'20000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000002',1,true,'STRIKE','{"plate_appearance_completed":true}')
  RETURNING id INTO event;
  IF NOT EXISTS (SELECT FROM swl_private.v59_fielding_event WHERE event_id=event
    AND credits @> jsonb_build_array(jsonb_build_object('player_id',defender,'position','C','putouts',1))) THEN
    RAISE EXCEPTION 'El ponche perdió el crédito automático';
  END IF;
END;
$catcher$;
""")
for proposal in (root, sf, strike):
    print((proposal / 'reversion.sql').read_text())
print("""
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.v59_fielding_event WHERE credits @> '[{"position":"C","putouts":1}]')
     OR to_regprocedure('swl_private.v59_credit_catcher_on_strikeout()') IS NOT NULL THEN
    RAISE EXCEPTION 'Reversión incompatible o crédito histórico perdido';
  END IF;
END $$;
SELECT 'SWL_PF13_67_76_79_VERIFIED';
""")
