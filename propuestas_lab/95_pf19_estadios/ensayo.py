"""Run with psycopg and a fresh swl_players_isolated database on PostgreSQL 17.11 loopback."""
from pathlib import Path

folder = Path(__file__).resolve().parent
fixture = folder.parent / "91_pf08_estadios/ensayo_integrado.py"
prefix = fixture.read_text().split('apply("91")', 1)[0]
ns = {"__file__": str(fixture)}
exec(compile(prefix, str(fixture), "exec"), ns)
db, scalar, apply, as_user = (ns[k] for k in ("db", "scalar", "apply", "as_user"))
sponsor, reviewer, outsider, stadium, home = (
    ns[k] for k in ("sponsor", "reviewer", "outsider", "stadium", "home")
)
assert scalar("SHOW server_version").startswith("17.11")
apply("91")
apply("95")
as_user(sponsor)
target = ns["stadium_submit"]("Segundo", 18.7, -69.8)
challenge = scalar("""SELECT (swl_pf_send_challenge_at_stadium(
  %s,NULL,'Rival',now()+interval '1 day',%s)).id""", (home, stadium))
db.execute("RESET ROLE")
game = ns["uid"](88)
db.execute("INSERT INTO public.swl_live_games VALUES (%s,'OFFICIAL')", (game,))
db.execute("UPDATE public.swl_v56_challenges SET game_id=%s WHERE id=%s", (game, challenge))

def catalog():
    return scalar("SELECT swl_pf_backoffice_stadium_catalog()")

def edition(revision, name="Estadio corregido"):
    db.execute("SELECT swl_pf_backoffice_stadium_edit(%s,%s,%s)", (stadium, revision,
        ns["namespace"]["Jsonb"]({"name": name, "municipality": "Nuevo municipio", "address": "Calle 2",
                     "latitude": 18.51, "longitude": -69.81})))

as_user(outsider)
ns["namespace"]["denied"]("SELECT swl_pf_backoffice_stadium_catalog()")
assert scalar("SELECT swl_pf_game_stadium(%s)", (game,))["photo_url"] is None
assert scalar("SELECT swl_pf_stadium_picture(%s,NULL)", (stadium,)) is None
as_user(reviewer, "aal1")
ns["namespace"]["denied"]("SELECT swl_pf_backoffice_stadium_catalog()")
as_user(reviewer)
row = next(item for item in catalog() if item["id"] == str(stadium))
assert row["photo_status"] == "pending"
edition(row["revision"])
try:
    edition(row["revision"])
except ns["namespace"]["psycopg"].Error as e:
    assert e.sqlstate == "40001"
else:
    raise AssertionError("stale edit")
db.execute("SELECT swl_pf_backoffice_stadium_decision(%s,false)", (stadium,))
assert next(item for item in catalog() if item["id"] == str(stadium))["photo_status"] == "private"
as_user(outsider)
assert scalar("SELECT swl_pf_game_stadium(%s)", (game,))["name"] == "Estadio corregido"
as_user(reviewer)
db.execute("SELECT swl_pf_backoffice_stadium_merge(%s,%s)", (stadium, target))
assert all(item["id"] != str(stadium) for item in catalog())
as_user(outsider)
assert scalar("SELECT swl_pf_game_stadium(%s)", (game,))["name"] == "Segundo"
apply("95", "reversion.sql")
assert scalar("SELECT stadium_id FROM swl_private.pf_challenge_stadium WHERE challenge_id=%s", (challenge,)) == stadium
assert scalar("SELECT count(*) FROM swl_private.pf_backoffice_audit WHERE action='stadium_edit'") == 1
assert scalar("SELECT count(*) FROM swl_private.pf_stadium_picture WHERE stadium_id=%s", (stadium,)) == 1
print("PF95: edición, MFA, control de versión, foto privada, fusión y reversión aprobados")
