"""Compose SQL for the proposed V5.9 fixture without connecting to a database."""
from pathlib import Path
import sys


folder = Path(__file__).resolve().parent
baseline = folder.parent / "45_auditoria_cl" / "SWL-Carreras-Limpias-transaccion-LAB.sql"
original = baseline.read_text(encoding="utf-8")
start = original.index("CREATE OR REPLACE FUNCTION public.swl_v57_spectator_box_source")
end = original.index("$source$;", start) + len("$source$;")
draft = (folder / "SWL-V59-borrador-no-ejecutar.sql").read_text(encoding="utf-8")
marker = "ROLLBACK;"
if not draft.rstrip().endswith(marker):
    raise ValueError("El ensayo exige un borrador que finalice en ROLLBACK.")

parts = [
    r"\set ON_ERROR_STOP on",
    (folder / "SWL-V59-fixture-aislado.sql").read_text(encoding="utf-8"),
    original[start:end],
    (folder / "SWL-V59-integridad-antes.sql").read_text(encoding="utf-8"),
    draft.rstrip()[:-len(marker)],
    (folder / "SWL-V59-pruebas-aisladas.sql").read_text(encoding="utf-8"),
    marker,
    (folder / "SWL-V59-integridad-despues.sql").read_text(encoding="utf-8"),
]
sys.stdout.write("\n".join(parts) + "\n")
