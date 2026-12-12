"""Contracts for 90 and 91 on a disposable PostgreSQL 17.11 database."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
fixture = root / "75_pf_backoffice/ensayo.py"
source = fixture.read_text()
boundary = "    # El corte debe bloquear"
assert source.count(boundary) == 1
namespace = {"__file__": str(fixture)}
exec(compile(source.split(boundary)[0], str(fixture), "exec"), namespace)
db, as_user, uid = (namespace[key] for key in ("db", "as_user", "uid"))
home, sponsor, reviewer, outsider, stadium = (
    namespace[key] for key in ("home", "sponsor", "reviewer", "outsider", "stadium")
)


db = namespace["db"] = namespace["psycopg"].connect(
    host="127.0.0.1", port=int(namespace["sys"].argv[1]),
    dbname="swl_players_isolated", user="postgres", autocommit=True,
)

def apply(folder, file="instalacion.sql"):
    db.execute("RESET ROLE")
    db.execute(next(root.glob(f"{folder}_*/{file}")).read_text(), prepare=False)


def scalar(sql, args=()):
    return db.execute(sql, args).fetchone()[0]


def stadium_submit(name, latitude, longitude):
    return scalar("SELECT swl_pf_stadium_submit(%s,%s,'Provincia','Municipio','','',%s::numeric,%s::numeric)",
                  (home, name, latitude, longitude))


apply("91")
as_user(sponsor)
assert stadium_submit("Estádio", 18.50015, -69.9) == stadium
target = stadium_submit("Otro estadio", 18.6, -69.8)
challenge = scalar("""SELECT (swl_pf_send_challenge_at_stadium(
  %s,NULL,'Rival',now()+interval '1 day',%s)).id""", (home,stadium))
db.execute("RESET ROLE")
away = uid(21)
db.execute("INSERT INTO public.teams VALUES(%s,%s)", (away,outsider))
db.execute("INSERT INTO public.team_admins VALUES(%s,%s,'active')", (away,outsider))
as_user(outsider)
assert scalar("SELECT count(*) FROM swl_pf_stadiums(%s) WHERE id=%s AND NOT approved", (away,stadium)) == 1
assert scalar("""SELECT (swl_pf_send_challenge_at_stadium(
  %s,NULL,'Rival visitante',now()+interval '1 day',%s)).id""", (away,stadium))
assert scalar("SELECT swl_pf_stadium_picture(%s,NULL)", (stadium,)) is None
as_user(reviewer)
db.execute("SELECT swl_pf_backoffice_stadium_decision(%s,true)", (target,))
as_user(reviewer, "aal1")
namespace["denied"]("SELECT swl_pf_backoffice_stadium_merge(%s,%s)", (stadium,target))
as_user(reviewer)
db.execute("SELECT swl_pf_backoffice_stadium_merge(%s,%s)", (stadium,target))
assert all(str(row["id"]) != str(stadium) for row in scalar("SELECT swl_pf_backoffice_stadiums()"))
db.execute("RESET ROLE")
assert scalar("SELECT actor_id::text FROM swl_private.pf91_stadium_merge WHERE source_id=%s", (stadium,)) == reviewer
assert scalar("SELECT stadium_id FROM swl_private.pf_challenge_stadium WHERE challenge_id=%s", (challenge,)) == stadium
apply("91", "reversion.sql")
assert scalar("SELECT count(*) FROM swl_private.pf91_stadium_merge") == 1
print("OK 91: deduplicación, uso inmediato, MFA, auditoría y reversión preservando enlaces")

db.execute("ALTER TABLE public.teams ADD COLUMN name text DEFAULT 'Equipo'")
templates = (root / "58_v59_alineaciones/SWL-V59-Alineaciones-transaccion-LAB.sql").read_text()
db.execute(templates[templates.index("CREATE FUNCTION swl_private.v59_lineup_template_snapshot"):
                     templates.index("CREATE FUNCTION public.swl_v59_lineup_templates")], prepare=False)
apply("73", "instalacion-candidata-concurrencia.sql")

def act(action, team, code=None, selected=challenge):
    return scalar("SELECT swl_pf_external_challenge(%s,%s,%s,%s)", (action,team,selected,code))

as_user(sponsor)
old_code = act("invite", home)["code"]
another = scalar("SELECT (swl_v56_send_challenge(%s,NULL,'Rival breve',now()+interval '1 day','Cancha')).id", (home,))
apply("90")
as_user(sponsor)
assert act("invite",home)["code"] == old_code
short = act("invite",home,selected=another)["code"]
assert re.fullmatch(r"SWL-[0-9]{6}", short) and short != old_code
as_user(outsider)
wrong = f"SWL-{(int(short[4:])+1)%1000000:06d}"
for _ in range(8):
    assert act("request",away,wrong)["submitted"] is False
assert act("request",away,short)["submitted"] is False
db.execute("RESET ROLE")
assert scalar("SELECT attempts FROM swl_private.pf90_attempts WHERE subject_kind='A' AND subject_id=%s", (outsider,)) == 9
db.execute("UPDATE swl_private.pf90_attempts SET window_start=now()-interval '16 minutes'")
as_user(outsider)
assert act("request",away,short)["submitted"] is True
apply("90","reversion.sql")
assert scalar("SELECT requested_team_id FROM swl_private.pf_external_invite WHERE challenge_id=%s", (another,)) is not None
assert scalar("SELECT code FROM swl_private.pf_external_invite WHERE challenge_id=%s", (another,)) != short
print("OK 90: código legado, seis dígitos, límite persistente y reversión sin perder solicitud")
