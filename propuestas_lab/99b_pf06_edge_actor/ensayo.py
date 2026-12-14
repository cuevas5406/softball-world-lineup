"""SQL contracts on PostgreSQL 17, synthetic values only."""
from pathlib import Path

folder = Path(__file__).resolve().parent
base = next(folder.parent.glob("81_*/ensayo.py"))
ctx = {"__file__": str(base)}
source = base.read_text().split('    role("authenticated")', 1)[0]
exec(compile(source, str(base), "exec"), ctx)
psycopg, sys = ctx["psycopg"], ctx["sys"]
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]), user="postgres",
                     dbname="swl_players_isolated", autocommit=True) as db:
    ctx["db"] = db
    run, role, reject = (ctx[k] for k in ("run","role","reject"))
    for actor in ("authenticator",):
        run("CREATE ROLE " + actor + " NOLOGIN")
    # Match the real LAB roster contract, including revoked admins and manager dates.
    run("ALTER TABLE public.team_admins ADD COLUMN revoked_at timestamptz")
    roster = next(folder.parent.glob("54_*/motor_lab.sql")).read_text()
    exact = roster.split("CREATE OR REPLACE FUNCTION public.swl_can_manage_roster(",1)[1].split("$function$")[1]
    run("DROP FUNCTION public.swl_can_manage_roster(uuid)")
    run("CREATE FUNCTION public.swl_can_manage_roster(p_team_id uuid) RETURNS boolean "
        "LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $test$"+exact+"$test$")
    install=(folder/"instalacion.sql").read_text()
    reverse=(folder/"reversion.sql").read_text()
    run(install)
    run(reverse)
    assert run("SELECT has_function_privilege('authenticated','public.swl_pf_my_identity_document(text,text,text)','EXECUTE')")
    run(install)
    role("authenticated")
    reject("42501",ctx["identity"],("save",))
    team,player,manager = (ctx[k] for k in ("team","player","manager"))
    rpc = "SELECT public.swl_pf99_edge_document(%s,%s,%s,%s,%s,%s)"
    env="v1."+"a"*45
    reject("42501",rpc,(manager,"save",None,None,"cedula",env))
    role("service_role")
    assert run("SELECT public.swl_push_dispatch_tick()")
    reject("42501",rpc,(manager,"save",None,None,"cedula",env))
    role("swl_pf99_edge",ctx["case"])
    reject("42501","SELECT swl_private.pf99b_can_manage_roster(%s,%s)",(team,manager))
    reject("22023",rpc,(manager,"save",None,None,"cedula","SYN-9903"))
    assert run(rpc,(manager,"save",None,None,"cedula",env))["registered"]
    assert run("SELECT current_setting('request.jwt.claim.sub')") == ctx["case"]
    reject("42501",rpc,(manager,"capture",team,player,"cedula",env))
    role("service_role")
    for scope in ("capture","export"):
        run(ctx["grant"],(team,player,manager,scope))
    role("swl_pf99_edge")
    assert run(rpc,(manager,"capture",team,player,"cedula",env))["registered"]
    assert run(rpc,(manager,"export",team,player,None,None))["number"]==env
    reject("42501",rpc,(ctx["case"],"export",team,player,None,None))
    role("postgres")
    run("UPDATE public.team_admins SET revoked_at=now()")
    role("swl_pf99_edge",manager)
    reject("42501",rpc,(manager,"export",team,player,None,None))
    role("postgres")
    run("INSERT INTO public.team_managers VALUES (%s,%s,'active',now()-interval '1 day',now()-interval '1 hour')",(team,manager))
    role("swl_pf99_edge")
    reject("42501",rpc,(manager,"export",team,player,None,None))
    role("postgres")
    run("UPDATE public.team_managers SET expires_at=now()+interval '1 hour'")
    role("swl_pf99_edge",ctx["case"])
    assert run(rpc,(manager,"export",team,player,None,None))["number"]==env
    role("postgres")
    assert run("SELECT count(*) FROM swl_private.pf_document_access") == 3
    assert run("SELECT convert_from(encrypted_number,'UTF8') FROM swl_private.pf_team_document")==env
    reject("P0001",reverse)
    run("ROLLBACK")
print("PF99B_SQL_VERIFIED")
