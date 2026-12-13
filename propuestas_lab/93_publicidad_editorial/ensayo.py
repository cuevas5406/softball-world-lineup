"""Run only against a fresh PostgreSQL 17.11 loopback database."""
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import time

folder = Path(__file__).resolve().parent
fixture = folder.parent / "75_pf_backoffice/ensayo.py"
source = fixture.read_text()
boundary = "    home = uid(20)"
assert source.count(boundary) == 1
ns = {"__file__": str(fixture)}
exec(compile(source.split(boundary)[0], str(fixture), "exec"), ns)
db = ns["db"] = ns["psycopg"].connect(host="127.0.0.1", port=int(ns["sys"].argv[1]),
                                      dbname="swl_players_isolated", user="postgres", autocommit=True)
as_user, denied, sponsor, reviewer = (ns[k] for k in ("as_user", "denied", "sponsor", "reviewer"))
Jsonb = ns["Jsonb"]

def action(op, kind, item=None, payload=None):
    return db.execute("SELECT public.swl_pf_editorial(%s,%s,%s,%s,%s)",
                      (op,kind,item and item["id"],item and item["revision"],
                       Jsonb(payload) if payload is not None else None)).fetchone()[0]

def visible():
    return db.execute("SELECT public.swl_pf_carousel()").fetchone()[0]

def rejected(callback, message):
    try:
        callback()
    except ns["psycopg"].Error as error:
        assert error.diag.message_primary == message, error
    else:
        raise AssertionError(f"Expected {message}")

with db:
    db.execute((folder / "instalacion.sql").read_text())
    as_user(sponsor,"aal1")
    denied("SELECT public.swl_pf_editorial('list','campaign')")
    as_user(reviewer)
    denied("SELECT public.swl_pf_editorial('list','carousel')")
    as_user(sponsor)
    content={"name":"Prueba","category":"Torneo","position":2,
             "image_url":"https://example.invalid/ad.png","destination":"https://wa.me/18294250699",
             "enabled":True,"starts_at":"2020-01-01T00:00:00Z","ends_at":"2099-01-01T00:00:00Z"}
    draft=action("draft","carousel",payload={"content":content})
    assert visible()==[]
    live=action("publish","carousel",draft)
    assert [v["name"] for v in visible()]==["Prueba"]
    assert "draft" not in visible()[0]
    changed=action("draft","carousel",live,{"content":{**content,"name":"Cambio"}})
    assert visible()[0]["name"]=="Prueba"
    rejected(lambda:action("publish","carousel",live),"PF93_CHANGED")
    action("publish","carousel",changed)
    assert visible()[0]["name"]=="Cambio"
    for name,extra in (("Antes",{"position":1}),("Futuro",{"starts_at":"2098-01-01T00:00:00Z"}),
                       ("Vencido",{"ends_at":"2021-01-01T00:00:00Z"}),("Apagado",{"enabled":False})):
        item=action("draft","carousel",payload={"content":{**content,"name":name,**extra}})
        action("publish","carousel",item)
    assert [v["name"] for v in visible()]==["Antes","Cambio"]
    campaign={**content,"website":"https://example.invalid","whatsapp":"18294250699"}
    cdraft=action("draft","campaign",payload={"content":campaign})
    db.execute("RESET ROLE")
    assert db.execute("SELECT count(*) FROM swl_private.v59_sponsor_campaign").fetchone()[0]==0
    as_user(sponsor)
    clive=action("publish","campaign",cdraft)
    assert clive["base_revision"]==0
    edit=action("draft","campaign",clive,{"content":{**campaign,"name":"Campaña editada"}})
    db.execute("RESET ROLE")
    assert db.execute("SELECT name FROM swl_private.v59_sponsor_campaign").fetchone()[0]=="Prueba"
    as_user(sponsor)
    clive=action("publish","campaign",edit)
    assert clive["base_revision"]==1
    # A queued writer must see the revision committed by the first connection.
    concurrent=action("draft","carousel",payload={"content":{**content,"enabled":False}})
    def competing_write():
        with ns["psycopg"].connect(host="127.0.0.1", port=int(ns["sys"].argv[1]),
            dbname="swl_players_isolated", user="postgres",autocommit=True,
            application_name="pf93_competing_write") as other:
            other.execute("SELECT set_config('request.jwt.claim.sub',%s,false)", (sponsor,))
            other.execute("SELECT set_config('request.jwt.claims',%s,false)",
                (json.dumps({"aal":"aal2","session_id":ns["sessions"][sponsor]}),))
            other.execute("SET ROLE authenticated")
            rejected(lambda:other.execute("SELECT swl_pf_editorial('publish','carousel',%s,%s)",
                 (concurrent["id"],concurrent["revision"])),"PF93_CHANGED")
    db.execute("RESET ROLE")
    with ThreadPoolExecutor(max_workers=1) as pool:
        with db.transaction():
            action("draft","carousel",concurrent,{"content":{**content,"enabled":False}})
            second=pool.submit(competing_write)
            for _ in range(80):
                db.execute("SELECT pg_stat_clear_snapshot()")
                if db.execute("""SELECT EXISTS (SELECT FROM pg_stat_activity
                      WHERE application_name='pf93_competing_write' AND wait_event_type='Lock')""").fetchone()[0]:
                    break
                time.sleep(.025)
            else:
                raise AssertionError("The contender did not wait on the row lock")
        second.result(timeout=5)
    db.execute("RESET ROLE")
    db.execute("SET ROLE anon")
    assert [v["name"] for v in visible()]==["Antes","Cambio"]
    denied("SELECT public.swl_pf_editorial('list','carousel')")
    db.execute("RESET ROLE")
    before=db.execute("SELECT count(*) FROM swl_private.pf93_editorial").fetchone()[0]
    db.execute((folder / "reversion.sql").read_text())
    assert db.execute("SELECT count(*) FROM swl_private.pf93_editorial").fetchone()[0]==before
    assert db.execute("SELECT count(*) FROM swl_private.v59_sponsor_campaign").fetchone()[0]==1
print("OK 93: borradores privados, revisiones, orden, horario, MFA, campaña activa y reversión")
