"""Exercise the audit projection in a fresh, loopback-only PostgreSQL fixture."""
from pathlib import Path

root = Path(__file__).resolve().parent
archive_fixture = root.parent / "78_pf_retiro_administrativo/ensayo.py"
prefix = archive_fixture.read_text().split("    for actor, session in sessions.items():", 1)[0]
ns = {"__file__": str(archive_fixture)}
exec(compile(prefix, str(archive_fixture), "exec"), ns)
connect, as_user, denied = (ns[key] for key in ("connect", "as_user", "denied"))
operator, approver, other = (ns[key] for key in ("operator", "approver", "other"))
with connect() as db:
    assert db.execute("SHOW server_version").fetchone()[0].startswith("17.11")
    db.execute((root.parent / "93_publicidad_editorial/instalacion.sql").read_text())
    db.execute((root / "instalacion.sql").read_text())
    for actor, session in ns["sessions"].items():
        db.execute("INSERT INTO auth.users(id) VALUES (%s)", (actor,))
        db.execute("INSERT INTO auth.sessions VALUES (%s,%s,NULL)", (session, actor))
    db.execute("INSERT INTO swl_private.pf_challenge_archive_operator VALUES (%s)", (operator,))
    db.execute("INSERT INTO swl_private.v59_ad_admin(user_id) VALUES (%s)", (approver,))
    for actor, action in [(operator, "challenge_archive_request"), (operator, "sponsor_create"),
                          (approver, "editorial_publish"), (other, "sponsor_update")]:
        db.execute("INSERT INTO swl_private.pf_backoffice_audit(account_id,action) VALUES (%s,%s)",
                   (actor, action))

    def query():
        return db.execute("SELECT public.swl_pf_backoffice_my_audit()").fetchone()[0]

    db.execute("SET ROLE anon")
    denied(query, "42501")
    as_user(db, operator, "aal1")
    denied(query, "42501")
    as_user(db, other)
    denied(query, "42501")
    as_user(db, operator)
    assert [entry["action"] for entry in query()] == ["challenge_archive_request"]
    as_user(db, approver)
    result = query()
    assert [entry["action"] for entry in result] == ["editorial_publish"]
    assert set(result[0]) == {"action", "target_id", "recorded_at"}
    db.execute("RESET ROLE")
    db.execute("DELETE FROM swl_private.v59_ad_admin WHERE user_id=%s", (approver,))
    as_user(db, approver)
    denied(query, "42501")
    db.execute("RESET ROLE")
    db.execute((root / "reversion.sql").read_text())
    assert db.execute("SELECT count(*) FROM swl_private.pf_backoffice_audit").fetchone()[0] == 4
    assert db.execute("SELECT to_regprocedure('public.swl_pf_backoffice_my_audit()')").fetchone()[0] is None
print("PF-19 audit: MFA, scopes, privacy, revocation and reversal passed")
