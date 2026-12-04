"""Run in a fresh PostgreSQL 17 instance on loopback, with logical WAL."""
import importlib.util
from pathlib import Path

folder = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location(
    "swl_base_fan", folder.parent / "55_v59_deshacer_cancelacion" / "ensayo.py"
)
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)

with base.connect() as conn:
    base.setup(conn)
    conn.execute("CREATE PUBLICATION supabase_realtime")
    conn.execute("ALTER TABLE public.teams ADD COLUMN team_code text")
    conn.execute((folder / "SWL-V59-fanatico-transaccion-LAB.sql").read_text(), prepare=False)
    conn.execute((folder / "regresion.sql").read_text(), prepare=False)
    print("OK proyección de Fanático, permisos, privacidad, buscador y señal de Realtime")
    conn.execute((folder / "SWL-V59-fanatico-reversion-LAB.sql").read_text(), prepare=False)
    assert conn.execute("""
      SELECT to_regprocedure('public.swl_v59_fan_game(uuid)') IS NULL
        AND to_regclass('public.swl_v59_fan_game_updates') IS NULL
        AND to_regclass('swl_private.v59_fan_adult_authorization') IS NOT NULL
    """).fetchone()[0]
    print("OK reversión verificada; se conservó la acreditación privada")
