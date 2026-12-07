"""Exercise PF-06 and PF-08 in a fresh PostgreSQL 17.11 instance on loopback."""
from pathlib import Path
import sys
import psycopg

root = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", user="postgres", port=int(sys.argv[1]),
                     dbname="swl_players_isolated", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("""
      CREATE SCHEMA extensions;
      CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
      CREATE SCHEMA vault;
      CREATE TABLE vault.decrypted_secrets(name text, decrypted_secret text);
      INSERT INTO vault.decrypted_secrets VALUES('swl_pf_document_key',repeat('A',40));
      INSERT INTO public.teams VALUES
        ('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002');
      INSERT INTO public.team_admins VALUES
        ('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','active');
      INSERT INTO public.players(id,universal_id) VALUES
        ('10000000-0000-4000-8000-000000000004','SWL-0001');
      INSERT INTO swl_private.player_identity VALUES
        ('10000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000004');
    """)
    db.execute((root / "instalacion.sql").read_text(), prepare=False)
    team = '10000000-0000-4000-8000-000000000001'
    manager = '10000000-0000-4000-8000-000000000002'
    player = '10000000-0000-4000-8000-000000000004'
    db.execute("DELETE FROM swl_private.player_identity")
    db.execute("INSERT INTO auth.users(id,email) VALUES(%s,'manager@example.invalid')",(manager,))
    db.execute("INSERT INTO public.rosters VALUES(%s,%s,false,NULL)",(team,player))

    def authenticated():
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",(manager,))
        db.execute("SET ROLE authenticated")

    def reject(call):
        try:
            call()
        except psycopg.errors.InsufficientPrivilege:
            pass
        else:
            raise AssertionError("Se esperaba denegación")

    def access(action):
        return db.execute("SELECT swl_pf_team_document(%s,%s,%s,'cedula','SYN-1234')",
                          (team,player,action)).fetchone()[0]

    def grant(scope):
        return db.execute("""SELECT swl_pf_register_document_consent(
           %s,%s,%s,%s,'EXP-SINTETICO',now()+interval '5 days')""",
           (team,player,manager,scope)).fetchone()[0]

    authenticated()
    reject(lambda: grant('capture'))
    reject(lambda: access('capture'))
    db.execute("SET ROLE service_role")
    capture = grant('capture')
    authenticated()
    assert access('capture') == {"registered":True}
    reject(lambda: access('export'))
    db.execute("SET ROLE service_role")
    export = grant('export')
    authenticated()
    assert access('export') == {"kind":"cedula","number":"SYN-1234"}
    db.execute("SET ROLE service_role")
    db.execute("SELECT swl_pf_revoke_document_consent(%s)",(export,))
    authenticated()
    reject(lambda: access('export'))
    db.execute("SET ROLE service_role")
    grant('export')
    db.execute("SELECT swl_pf_revoke_document_consent(%s)",(capture,))
    authenticated()
    reject(lambda: access('export'))
    db.execute("RESET ROLE")
    assert db.execute("SELECT count(*) FROM swl_private.pf_document_access").fetchone()[0] == 2
    db.execute((root / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.pf_team_document").fetchone()[0] == 1
    print("OK sin identidad vinculada, doble alcance, cifrado, auditoría y revocación")
