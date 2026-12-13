"""Run against fresh PostgreSQL 17.11 on loopback only."""
from pathlib import Path

folder = Path(__file__).resolve().parent
fixture = next(folder.parent.glob("96_*/ensayo.py"))
prefix = fixture.read_text().split('apply("96", "reversion.sql")', 1)[0]
ns = {"__file__": str(fixture)}
exec(compile(prefix, str(fixture), "exec"), ns)
apply, scalar, db, as_user = (ns[k] for k in ("apply", "scalar", "db", "as_user"))
sponsor, reviewer = ns["sponsor"], ns["reviewer"]
fixture_ns = ns["context"]["ns"]["namespace"]
Jsonb, Error = fixture_ns["Jsonb"], fixture_ns["psycopg"].Error

db.execute("RESET ROLE")
db.execute("GRANT EXECUTE ON FUNCTION public.swl_v59_sponsor_campaigns(uuid[]) TO authenticated")
apply("97")
as_user(reviewer)
audit = scalar("SELECT swl_pf_backoffice_my_audit()")
merge = next(row for row in audit if row["action"] == "stadium_merge")
assert merge["object_name"] == "Estadio corregido" and merge["destination_name"] == "Segundo"
try:
    scalar("SELECT swl_pf_editorial('list','carousel')")
except Error as error:
    assert error.sqlstate == "42501"
else:
    raise AssertionError("Non-sponsor accessed editorial")

def editorial(op, kind, item=None, payload=None):
    return scalar("SELECT swl_pf_editorial(%s,%s,%s,%s,%s)", (
        op,kind,item and item["id"],item and item["revision"],Jsonb(payload) if payload else None))

def campaign(name, zones):
    return {"name":name,"image_url":"https://example.invalid/ad.png",
            "destination":"https://example.invalid","website":"https://example.invalid",
            "enabled":True,"starts_at":"2020-01-01","ends_at":"2090-01-01",
            "position":1,"category":"Promoción","zones":zones}

zone = {"level":"sector","province":"Duarte","municipality":"San Francisco de Macorís","sector":"Centro"}
as_user(sponsor)
base = campaign("Cuevas Burger", [])
initial = editorial("draft","campaign",payload={"content":base})
editorial("publish","campaign",initial)
assert scalar("SELECT name FROM swl_v59_sponsor_campaigns()") == "Cuevas Burger"
for kind in ["campaign","carousel"]:
    try:
        editorial("draft",kind,payload={"content":campaign("Error",[{"level":"radius","km":5000}])})
    except Error as error:
        assert error.diag.message_primary == "PF97_INVALID_ZONES"
    else:
        raise AssertionError("Invalid area accepted")
    item=editorial("draft",kind,payload={"content":campaign("Local", [zone])})
    placement="banner" if kind=="campaign" else kind
    assert all(row["name"]!="Local" for row in scalar("SELECT swl_pf_ad_placement(%s)",(placement,)))
    editorial("publish",kind,item)
    assert any(row["name"]=="Local" and row["zones"]==[zone]
               for row in scalar("SELECT swl_pf_ad_placement(%s)",(placement,)))
assert scalar("SELECT swl_pf_carousel()") == []
assert scalar("SELECT count(*) FROM swl_v59_sponsor_campaigns()") == 1
audit = scalar("SELECT swl_pf_backoffice_my_audit()")
assert any(row["object_name"] == "Cuevas Burger" and row["target_id"] for row in audit)
try:
    apply("97","reversion.sql")
except Error as error:
    assert error.diag.message_primary == "PF97_REVERSION_COBERTURA_EXISTENTE"
    db.execute("ROLLBACK")
else:
    raise AssertionError("Rollback would expose local campaigns nationally")
db.execute("UPDATE swl_private.pf93_editorial SET live=live-'zones'")
apply("97","reversion.sql")
assert scalar("SELECT count(*) FROM swl_private.v59_sponsor_campaign") == 2
print("PF97: aislamiento de espacios, publicación, auditoría nominal y reversión segura")
