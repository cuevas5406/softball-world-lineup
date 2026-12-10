"""PF-19: ensayo desechable de autorización; no usar LAB."""
from pathlib import Path
import sys
import psycopg
from psycopg.types.json import Jsonb

root = Path(__file__).resolve().parent
with psycopg.connect(host="127.0.0.1", port=int(sys.argv[1]),
                     dbname="swl_players_isolated", user="postgres", autocommit=True) as db:
    assert db.execute("SHOW server_version_num").fetchone()[0] == "170011"
    db.execute((root.parent / "56_v59_peloteros/ensayo.sql").read_text(), prepare=False)
    db.execute("""
    CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid,not_after timestamptz);
    CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS
      $$ SELECT coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
    """, prepare=False)
    db.execute("CREATE TABLE public.swl_live_games(id uuid PRIMARY KEY,status text)")
    challenges = (root.parent / "02_retos.sql").read_text()
    db.execute(challenges[challenges.index("create table public.swl_v56_challenges"):
                          challenges.index("create function public.swl_v56_act_challenge")], prepare=False)
    for proposal in ("69_pf_estadios", "71_pf_estadio_partido", "72_pf_revision_estadios"):
        db.execute((root.parent / proposal / "instalacion.sql").read_text(), prepare=False)
    # Campaigns and stadiums use their archived implementations. Auth uses synthetic claims.
    source=(root.parent / "53_v59/SWL-V59-borrador-no-ejecutar.sql").read_text()
    db.execute(source[source.index("CREATE TABLE swl_private.v59_sponsor_campaign"):
        source.index("-- El borrador termina en ROLLBACK")],prepare=False)
    legacy = ["swl_v59_manage_sponsor(uuid,integer,jsonb)", "swl_pf_stadium_review_queue()",
              "swl_pf_stadium_review_decision(uuid,boolean)"]
    def legacy_acl():
        return [db.execute("SELECT proacl FROM pg_proc WHERE oid=%s::regprocedure", (fn,)).fetchone()[0]
                for fn in legacy]
    original_acl = legacy_acl()
    db.execute((root / "candidata.sql").read_text(),prepare=False)
    def uid(n): return f"10000000-0000-4000-8000-{n:012d}"
    sponsor, reviewer, outsider = map(uid,range(1,4))
    sessions={actor:uid(i+10) for i,actor in enumerate((sponsor,reviewer,outsider))}
    for actor,session in sessions.items():
        db.execute("INSERT INTO auth.users(id) VALUES(%s)",(actor,))
        db.execute("INSERT INTO auth.sessions VALUES(%s,%s,NULL)",(session,actor))
    db.execute("INSERT INTO swl_private.v59_ad_admin VALUES(%s)",(sponsor,))
    db.execute("INSERT INTO swl_private.pf_stadium_reviewer VALUES(%s)",(reviewer,))

    def as_user(actor,aal="aal2",session=None):
        import json
        db.execute("RESET ROLE")
        db.execute("SELECT set_config('request.jwt.claim.sub',%s,false)",(actor,))
        db.execute("SELECT set_config('request.jwt.claims',%s,false)",
            (json.dumps({"aal":aal,"session_id":session or sessions[actor]}),))
        db.execute("SET ROLE authenticated")
    def caps():
        return db.execute("SELECT swl_pf_backoffice_capabilities()").fetchone()[0]
    def denied(query,args=(),state="42501"):
        try: db.execute(query,args)
        except psycopg.Error as e: assert e.sqlstate==state,e
        else: raise AssertionError("Operación indebidamente aceptada")
    home = uid(20)
    png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jU1sAAAAASUVORK5CYII="
    db.execute("INSERT INTO public.teams VALUES(%s,%s)", (home,sponsor))
    db.execute("INSERT INTO public.team_admins VALUES(%s,%s,'active')", (home,sponsor))
    as_user(sponsor)
    stadium = db.execute("""SELECT swl_pf_stadium_submit_with_photo(
        %s,'Estadio','Provincia','Municipio','','Dirección',18.5,-69.9,%s)""",
        (home,png)).fetchone()[0]
    # El corte debe bloquear las rutas administrativas directas incluso con AAL2.
    for actor in (sponsor, reviewer, outsider):
        for aal in ("aal1", "aal2"):
            as_user(actor, aal)
            denied("SELECT swl_v59_manage_sponsor(NULL,NULL,NULL)")
            denied("SELECT * FROM swl_pf_stadium_review_queue()")
            denied("SELECT swl_pf_stadium_review_decision(%s,true)",(stadium,))
    as_user(sponsor,"aal1")
    assert caps()=={"sponsors":False,"stadiums":False}
    denied("SELECT swl_pf_backoffice_sponsors()")
    as_user(sponsor,session=sessions[reviewer])
    assert caps()=={"sponsors":False,"stadiums":False}
    as_user(outsider)
    assert caps()=={"sponsors":False,"stadiums":False}
    denied("SELECT swl_pf_backoffice_stadiums()")
    as_user(sponsor)
    assert caps()=={"sponsors":True,"stadiums":False}
    denied("SELECT swl_pf_backoffice_stadium_decision(%s,true)",(stadium,))
    denied("SELECT swl_pf_backoffice_stadium_picture(%s)",(stadium,))
    data={"name":"Ensayo","image_url":"https://example.invalid/banner.png","whatsapp":"18095550123",
          "enabled":False,"starts_at":"2026-12-01T00:00:00Z","ends_at":"2027-01-01T00:00:00Z"}
    created=db.execute("SELECT swl_pf_backoffice_sponsors(NULL,NULL,%s)",(Jsonb(data),)).fetchone()[0]
    assert created["revision"]==0
    denied("SELECT swl_pf_backoffice_sponsors(%s,99,%s)",(created["id"],Jsonb(data)),"40001")
    denied("SELECT * FROM swl_private.pf_backoffice_audit")
    as_user(reviewer)
    assert caps()=={"sponsors":False,"stadiums":True}
    denied("SELECT swl_pf_backoffice_sponsors()")
    assert db.execute("SELECT swl_pf_backoffice_stadium_picture(%s)",(stadium,)).fetchone()[0]==png
    assert db.execute("SELECT swl_pf_stadium_picture(%s)",(stadium,)).fetchone()[0] is None
    db.execute("SELECT swl_pf_backoffice_stadium_decision(%s,true)",(stadium,))
    as_user(outsider)
    assert db.execute("SELECT swl_pf_stadium_picture(%s)",(stadium,)).fetchone()[0]==png
    db.execute("RESET ROLE")
    assert db.execute("SELECT approved FROM swl_private.pf_stadium WHERE id=%s",(stadium,)).fetchone()[0]
    assert db.execute("SELECT action FROM swl_private.pf_backoffice_audit ORDER BY id").fetchall()==[("sponsor_create",),("stadium_approve",)]
    db.execute("DELETE FROM auth.sessions WHERE id=%s",(sessions[reviewer],))
    as_user(reviewer)
    denied("SELECT swl_pf_backoffice_stadiums()")
    db.execute("RESET ROLE")
    db.execute("UPDATE auth.sessions SET not_after=now()-interval '1 second' WHERE id=%s",(sessions[sponsor],))
    as_user(sponsor)
    denied("SELECT swl_pf_backoffice_sponsors()")
    db.execute("RESET ROLE")
    db.execute((root/"reversion.sql").read_text(),prepare=False)
    assert db.execute("SELECT count(*) FROM swl_private.pf_backoffice_audit").fetchone()[0]==2
    assert [sorted(acl or []) for acl in legacy_acl()] == [sorted(acl or []) for acl in original_acl]
    assert db.execute("SELECT count(*) FROM swl_private.pf_stadium_picture").fetchone()[0]==1
    assert db.execute("SELECT count(*) FROM swl_private.v59_sponsor_campaign").fetchone()[0]==1
    print("PF19_ISOLATED_AUTHORIZATION_VERIFIED")
