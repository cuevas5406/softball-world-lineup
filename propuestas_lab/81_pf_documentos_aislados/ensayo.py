"""Integration test against a fresh PostgreSQL 17.11 process on loopback."""
from pathlib import Path
import secrets
import sys

import psycopg

root = Path(__file__).resolve().parent
team = "10000000-0000-4000-8000-000000000001"
manager = "10000000-0000-4000-8000-000000000002"
player = "10000000-0000-4000-8000-000000000004"
case = "10000000-0000-4000-8000-000000000005"
key = secrets.token_hex(32)

with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]), user="postgres",
                     dbname="swl_players_isolated", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"

    def run(sql, params=None):
        cursor = db.execute(sql, params, prepare=False)
        return cursor.fetchone()[0] if cursor.description else None

    def role(name, actor=manager):
        run("RESET ROLE")
        run("SELECT set_config('request.jwt.claim.sub',%s,false)", (actor,))
        run("SET ROLE " + name)

    def reject(code, sql, params=None):
        try:
            run(sql, params)
        except psycopg.Error as error:
            assert error.sqlstate == code, error
        else:
            raise AssertionError(f"Expected SQLSTATE {code}")

    run((root.parent / "56_v59_peloteros/ensayo.sql").read_text())
    run("""
      CREATE SCHEMA extensions;
      CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
      CREATE SCHEMA vault;
      CREATE TABLE vault.decrypted_secrets(name text, decrypted_secret text);
      INSERT INTO vault.decrypted_secrets VALUES('dispatch-fixture','synthetic-dispatch');
      GRANT USAGE ON SCHEMA vault,swl_private TO service_role,authenticated;
      GRANT SELECT ON vault.decrypted_secrets TO service_role;
      CREATE FUNCTION public.swl_push_dispatch_tick() RETURNS boolean
        LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
        SELECT EXISTS(SELECT FROM vault.decrypted_secrets
          WHERE name='dispatch-fixture' AND decrypted_secret='synthetic-dispatch') $$;
      REVOKE ALL ON FUNCTION public.swl_push_dispatch_tick() FROM PUBLIC;
      GRANT EXECUTE ON FUNCTION public.swl_push_dispatch_tick() TO service_role;
    """)
    run("INSERT INTO auth.users(id,email) VALUES (%s,'synthetic@example.invalid')", (manager,))
    run("INSERT INTO public.teams VALUES (%s,%s)", (team, manager))
    run("INSERT INTO public.team_admins VALUES (%s,%s,'active')", (team, manager))
    run("INSERT INTO public.players(id,universal_id) VALUES (%s,'SWL-0001')", (player,))
    run("INSERT INTO swl_private.player_identity VALUES (%s,%s)", (manager, player))
    run("INSERT INTO public.rosters VALUES (%s,%s,false,NULL)", (team, player))
    run((root / "instalacion.sql").read_text())

    identity = "SELECT public.swl_pf_my_identity_document(%s,'cedula','SYN-1234')"
    roster = "SELECT public.swl_pf_team_document(%s,%s,%s,'cedula','SYN-5678')"
    grant = """SELECT public.swl_pf_register_document_consent(
      %s,%s,%s,%s,'EXP-SINTETICO',now()+interval '5 days')"""
    role("authenticated")
    reject("P0001", identity, ("save",))
    reject("42501", grant, (team, player, manager, "capture"))
    reject("42501", roster, (team, player, "capture"))

    role("postgres")
    run("INSERT INTO swl_private.pf_document_key(material) VALUES (%s)", (key,))
    for name in ("anon", "authenticated", "service_role"):
        role(name)
        reject("42501", "SELECT material FROM swl_private.pf_document_key")
        reject("42501", "UPDATE swl_private.pf_document_key SET material=repeat('a',64)")
        reject("42501", "SELECT swl_private.pf_purge_documents()")
    assert run("SELECT public.swl_push_dispatch_tick()")
    assert run("SELECT count(*) FROM vault.decrypted_secrets") == 1
    capture = run(grant, (team, player, manager, "capture"))
    export = run(grant, (team, player, manager, "export"))
    role("authenticated", case)
    reject("42501", roster, (team, player, "export"))
    reject("42501", identity, ("status",))
    role("authenticated")
    assert run(identity, ("save",)) == {"registered": True, "kind": "cedula"}
    assert run(roster, (team, player, "capture")) == {"registered": True}
    assert run(roster, (team, player, "export"))["number"] == "SYN-5678"
    role("postgres")
    assert run("""SELECT encrypted_number <> convert_to('SYN-5678','UTF8')
      FROM swl_private.pf_team_document""")
    run("TRUNCATE swl_private.pf_document_key")
    role("authenticated")
    reject("P0001", roster, (team, player, "export"))
    role("postgres")
    run("INSERT INTO swl_private.pf_document_key(material) VALUES (%s)", (secrets.token_hex(32),))
    role("authenticated")
    reject("39000", roster, (team, player, "export"))
    role("postgres")
    run("UPDATE swl_private.pf_document_key SET material=%s", (key,))
    role("authenticated")
    assert run(roster, (team, player, "export"))["number"] == "SYN-5678"

    role("service_role")
    run("SELECT public.swl_pf_revoke_document_consent(%s)", (export,))
    role("authenticated")
    reject("42501", roster, (team, player, "export"))
    assert run(identity, ("remove",)) == {"registered": False}
    reject("55000", identity, ("save",))
    role("service_role")
    run(grant, (team, player, manager, "export"))
    run("SELECT public.swl_pf_revoke_document_consent(%s)", (capture,))
    run(grant, (team, player, manager, "capture"))
    role("authenticated")
    reject("42501", roster, (team, player, "export"))
    reject("55000", roster, (team, player, "capture"))
    role("postgres")
    assert run("SELECT swl_private.pf_purge_documents()") == 0
    run("UPDATE swl_private.pf_identity_document SET withdrawn_at=now()-interval '721 hours'")
    run("UPDATE swl_private.pf_document_consent SET revoked_at=now()-interval '721 hours' WHERE id=%s", (capture,))
    retained = run("SELECT retention_id FROM swl_private.pf_team_document")
    run("SELECT swl_private.pf_set_document_hold(%s,%s,true)", (retained, case))
    assert run("SELECT swl_private.pf_purge_documents()") == 1
    assert run("SELECT count(*) FROM swl_private.pf_team_document") == 1
    run("SELECT swl_private.pf_set_document_hold(%s,%s,false)", (retained, case))
    assert run("SELECT swl_private.pf_purge_documents()") == 1
    assert run("SELECT swl_private.pf_purge_documents()") == 0
    assert run("SELECT count(*) FROM swl_private.pf_document_retention_audit") == 4
    assert run("SELECT count(*) FROM swl_private.pf_document_access") == 3

    role("authenticated")
    assert run(identity, ("save",))["registered"]
    role("postgres")
    run((root / "reversion.sql").read_text())
    assert run("SELECT count(*) FROM swl_private.pf_identity_document") == 1
    assert run("SELECT count(*) FROM swl_private.pf_document_retention_audit") == 4
    assert run("SELECT public.swl_push_dispatch_tick()")
    print("OK PostgreSQL 17.11: ACL, AES, recuperación, consentimientos, purga, retención legal, auditoría y reversión")
