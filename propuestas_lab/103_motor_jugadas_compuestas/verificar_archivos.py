"""Static verification only; does not connect to, or execute SQL against, PostgreSQL."""
from pathlib import Path
import hashlib
import json
import re

folder = Path(__file__).resolve().parent
meta = json.loads((folder / "motor_lab_metadatos.json").read_text())
install = (folder / "instalacion.sql").read_text()
revert = (folder / "reversion.sql").read_text()
by_signature = {(f["schema_name"]+"."+f["signature"] if f["schema_name"]=="public" else f["signature"]): f
                for f in meta["functions"]}
for f in meta["functions"]:
    assert hashlib.md5(f["definition"].split("$function$")[1].encode()).hexdigest() == f["body_md5"], f["signature"]
def patches(sql):
    return {sig: definition for sig, definition in re.findall(
        r"target regprocedure := '([^']+)'::regprocedure;[\s\S]*?EXECUTE \$pf103def\$([\s\S]*?)\$pf103def\$;",sql)}
a,b=patches(install),patches(revert)
assert len(a)==len(b)==7 and a.keys()==b.keys()
for sig, new in a.items():
    f=by_signature[sig]
    assert b[sig]==f["definition"], sig
    assert f["body_md5"] in install
    assert "md5($pf103body$"+new.split("$function$")[1]+"$pf103body$)" in revert
    assert new != b[sig]
for s in [install,revert]:
    assert "BEGIN;" in s and s.strip().endswith("COMMIT;")
    assert s.count("PF103_FUNCTION_METADATA_DRIFT")==7
assert "PF103_REVERSION_REQUIRES_DATA_PRESERVING_MIGRATION" in revert
assert "FROM PUBLIC,anon,authenticated,service_role" in install
assert "swl_v56_lock_batting_turn" in install
assert "NOT EXISTS (" in a["public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)"]
for path in ["instalacion.sql","reversion.sql"]:
    print(hashlib.sha256((folder/path).read_bytes()).hexdigest(),path)
print("PF103_STATIC_METADATA_31_AND_REVERSIBLE_DEFINITIONS_7_OK")
