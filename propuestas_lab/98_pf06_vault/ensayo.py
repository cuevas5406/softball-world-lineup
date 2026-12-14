"""Postgres loopback only. Vault models encrypted storage using pgcrypto."""
from pathlib import Path

folder = Path(__file__).resolve().parent
base = next(folder.parent.glob("81_*/ensayo.py"))
prefix = base.read_text().split('    role("authenticated")', 1)[0]
ctx = {"__file__": str(base)}
exec(compile(prefix, str(base), "exec"), ctx)
psycopg, sys = ctx["psycopg"], ctx["sys"]
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]), user="postgres",
                     dbname="swl_players_isolated", autocommit=True) as db:
    run, role, reject = (ctx[k] for k in ("run","role","reject"))
    ctx["db"] = db
    run("""
      CREATE ROLE authenticator NOLOGIN;
      SET pgaudit.log_parameter='off';
      ALTER TABLE vault.decrypted_secrets RENAME TO old_fixture;
      CREATE TABLE vault.secrets(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),name text UNIQUE,secret bytea);
      CREATE FUNCTION vault.create_secret(material text, label text, description text) RETURNS uuid
      LANGUAGE sql AS $$ INSERT INTO vault.secrets(name,secret)
      VALUES(label,extensions.pgp_sym_encrypt(material,'fixture-instance-key')) RETURNING id $$;
      INSERT INTO vault.secrets(name,secret) SELECT name,extensions.pgp_sym_encrypt(decrypted_secret,
        'fixture-instance-key') FROM vault.old_fixture;
      CREATE VIEW vault.decrypted_secrets AS SELECT name,
        extensions.pgp_sym_decrypt(secret,'fixture-instance-key') AS decrypted_secret FROM vault.secrets;
      GRANT SELECT ON vault.decrypted_secrets TO service_role;
      CREATE OR REPLACE FUNCTION public.swl_push_dispatch_tick() RETURNS boolean
        LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
        SELECT EXISTS(SELECT FROM vault.decrypted_secrets WHERE name='dispatch-fixture') $$;
      CREATE SCHEMA cron;
      CREATE TABLE cron.job(jobname text,active boolean,username text,command text);
      INSERT INTO cron.job VALUES('swl-push-dispatch-minute',true,'postgres','SELECT public.swl_push_dispatch_tick();');
    """)
    install = (folder/"instalacion.sql").read_text()
    revert = (folder/"reversion.sql").read_text()
    run("SET pgaudit.log_parameter='on'")
    reject("P0001",install)
    run("ROLLBACK")
    assert run("SELECT count(*) FROM vault.secrets")==1
    run("SET pgaudit.log_parameter='off'")
    run(install)
    run(revert)
    assert run("SELECT count(*) FROM vault.secrets")==1
    assert run("SELECT has_table_privilege('service_role','vault.decrypted_secrets','SELECT')")
    run(install)
    for actor in ("anon","authenticated","service_role","authenticator"):
        role(actor)
        reject("42501","SELECT decrypted_secret FROM vault.decrypted_secrets")
        reject("42501","SELECT swl_private.pf98_document_key()")
    role("service_role")
    assert run("SELECT public.swl_push_dispatch_tick()")
    team,player,manager = (ctx[k] for k in ("team","player","manager"))
    roster,identity,grant = (ctx[k] for k in ("roster","identity","grant"))
    role("authenticated")
    reject("42501",roster,(team,player,"capture"))
    assert run(identity,("save",))["registered"]
    role("service_role")
    for scope in ("capture","export"):
        run(grant,(team,player,manager,scope))
    role("authenticated")
    assert run(roster,(team,player,"capture"))["registered"]
    assert run(roster,(team,player,"export"))["number"]=="SYN-5678"
    role("postgres")
    run("CREATE TEMP TABLE encrypted_backup AS SELECT * FROM vault.secrets")
    run("DELETE FROM vault.secrets WHERE name='swl_pf98_document_key'")
    role("authenticated")
    reject("P0001",roster,(team,player,"export"))
    role("postgres")
    run("INSERT INTO vault.secrets SELECT * FROM encrypted_backup WHERE name='swl_pf98_document_key'")
    role("authenticated")
    assert run(roster,(team,player,"export"))["number"]=="SYN-5678"
    role("postgres")
    reject("P0001",revert)
    run("ROLLBACK")
    if len(sys.argv)>2:
        key = run("SELECT swl_private.pf98_document_key()")
        assert len(key)==64 and key not in Path(sys.argv[2]).read_text()
print("PF98: synthetic documents, role isolation, dispatch, recovery fixture, log guard and reversal passed")
