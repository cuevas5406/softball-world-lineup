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
    documents = root.parent / "68_pf_documentos"
    for folder in (documents, root):
        db.execute((folder / "instalacion.sql").read_text(), prepare=False)

    def user(number):
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",
                   (f"10000000-0000-4000-8000-{number:012d}",))
        db.execute("SET ROLE authenticated")

    def rejects(sql, state):
        try:
            db.execute(sql)
        except psycopg.Error as error:
            assert error.sqlstate == state, error
        else:
            raise AssertionError("Operación indebidamente aceptada")

    user(2)
    assert db.execute("SELECT swl_pf_my_identity_document('status')").fetchone()[0] == {"registered":False}
    assert db.execute("SELECT swl_pf_my_identity_document('save','cedula','DOC-1234')").fetchone()[0] == {
        "registered": True, "kind":"cedula",
    }
    rejects("SELECT * FROM swl_private.pf_identity_document","42501")
    user(3)
    rejects("SELECT swl_pf_my_identity_document('status')","42501")
    db.execute("RESET ROLE")
    assert db.execute("""SELECT encrypted_number != convert_to('DOC-1234','UTF8'),
      extensions.pgp_sym_decrypt(encrypted_number,repeat('A',40))
      FROM swl_private.pf_identity_document""").fetchone() == (True,"DOC-1234")
    user(2)
    assert db.execute("SELECT swl_pf_my_identity_document('remove')").fetchone()[0] == {"registered":False}
    assert db.execute("SELECT swl_pf_my_identity_document('save','pasaporte','SYN-4321')").fetchone()[0]["registered"]

    submit = """SELECT swl_pf_stadium_submit('10000000-0000-4000-8000-000000000001',
      'Estadio de prueba','Santo Domingo','Este','','',18.51,-69.82)"""
    stadium = db.execute(submit).fetchone()[0]
    rejects(submit,"23505")
    rejects(submit.replace("18.51","91"),"22023")
    assert db.execute("""SELECT id FROM swl_pf_stadiums(
       '10000000-0000-4000-8000-000000000001','prueba')""").fetchone()[0] == stadium
    user(3)
    rejects(submit,"42501")
    assert db.execute("SELECT count(*) FROM swl_pf_stadiums()").fetchone()[0] == 0
    db.execute("RESET ROLE")
    db.execute("UPDATE swl_private.pf_stadium SET approved=true")
    user(3)
    assert db.execute("SELECT count(*) FROM swl_pf_stadiums(NULL,'SANTO DOMINGO')").fetchone()[0] == 1
    db.execute("RESET ROLE")
    for folder, function in ((root, "swl_pf_stadiums(uuid,text)"),
                             (documents, "swl_pf_my_identity_document(text,text,text)")):
        assert not db.execute("SELECT has_function_privilege('anon',%s,'EXECUTE')",(function,)).fetchone()[0]
        db.execute((folder / "reversion.sql").read_text(), prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.pf_stadium").fetchone()[0] == 1
    assert db.execute("SELECT count(*) FROM swl_private.pf_identity_document").fetchone()[0] == 1
    print("OK PF-06 cifrado, alcance por identidad y reversión; PF-08 ACL, visibilidad y duplicados")
