"""Reuses the stadium fixture in a fresh PostgreSQL 17.11 loopback database."""
from pathlib import Path

fixture = next(Path(__file__).resolve().parents[1].glob("95_*/ensayo.py"))
prefix = fixture.read_text().split('apply("95", "reversion.sql")', 1)[0]
context = {"__file__": str(fixture)}
exec(compile(prefix, str(fixture), "exec"), context)
apply, scalar, as_user = (context[key] for key in ("apply", "scalar", "as_user"))
reviewer, sponsor, stadium, target, db = (
    context[key] for key in ("reviewer", "sponsor", "stadium", "target", "db")
)
apply("74", "candidata.sql")
apply("78")
apply("93")
apply("94")
apply("96")
as_user(reviewer)
rows = scalar("SELECT public.swl_pf_backoffice_my_audit()")
merge = next(row for row in rows if row["action"] == "stadium_merge")
assert merge["target_id"] == str(stadium) and merge["destination_id"] == str(target)
assert any(row["action"] == "stadium_edit" for row in rows)
as_user(sponsor)
assert not scalar("SELECT public.swl_pf_backoffice_my_audit()")
as_user(reviewer, "aal1")
context["ns"]["namespace"]["denied"]("SELECT public.swl_pf_backoffice_my_audit()")
apply("96", "reversion.sql")
as_user(reviewer)
assert [row["action"] for row in scalar("SELECT public.swl_pf_backoffice_my_audit()")] == ["stadium_private"]
db.execute("RESET ROLE")
assert scalar("SELECT count(*) FROM swl_private.pf91_stadium_merge") == 1
assert scalar("SELECT count(*) FROM swl_private.pf_backoffice_audit WHERE action='stadium_edit'") == 1
print("PF96: edición y unificación visibles por titular con MFA; reversión preserva filas")
