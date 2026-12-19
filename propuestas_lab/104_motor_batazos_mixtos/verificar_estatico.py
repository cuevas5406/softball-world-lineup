"""PF104 static contract. No connection, no SQL execution."""
from pathlib import Path
import hashlib
import re

HERE = Path(__file__).resolve().parent
BASE = HERE.parent / "103_motor_jugadas_compuestas" / "instalacion.sql"
EXPECTED_103 = "b0392311518398c90766de48d951723a73e3641fb7460a118a3ac310679aa720"
EXPECTED = {
    "swl_private.pf103_record",
    "swl_private.pf103_undo",
    "public.swl_v59_record_fielding_play",
    "public.swl_v53_batting_stats",
    "swl_private.game_batting",
    "public.swl_v59_spectator_box_source",
    "public.swl_v57_spectator_box_source",
    "public.swl_v56_special_play",
}

def body(definition):
    match = re.search(r"\bAS\s+(\$\w+\$)", definition, re.I)
    assert match, "missing SQL body delimiter"
    return definition[match.end():].split(match[1], 1)[0]

def md5(definition):
    return hashlib.md5(body(definition).encode()).hexdigest()

def name(definition):
    return re.search(r"FUNCTION ([^(]+)\(", definition)[1]

def original_defs(sql):
    defs = {}
    for definition in re.findall(r"EXECUTE \$pf103def\$(CREATE OR REPLACE FUNCTION.*?)\n\$pf103def\$;", sql, re.S):
        defs[name(definition)] = definition
    for fun, tag in (("pf103_record","body"),("pf103_undo","undo")):
        definition = re.search(r"CREATE FUNCTION swl_private\."+fun+r".*?\$"+tag+r"\$;", sql,re.S)[0]
        definition = definition.replace("CREATE FUNCTION","CREATE OR REPLACE FUNCTION",1)
        defs[name(definition)] = definition
    return defs

def patches(sql):
    result = {}
    for block in re.findall(r"DO \$pf104_patch\$(.*?)END \$pf104_patch\$;", sql,re.S):
        before, after = re.findall(r"md5\(prosrc\).*?IS DISTINCT FROM '([0-9a-f]{32})'",block,re.S)
        definition = re.search(r"EXECUTE \$pf104_new\$(.*?)\$pf104_new\$;",block,re.S)[1]
        key = name(definition)
        assert key not in result
        assert md5(definition) == after, key
        assert "to_jsonb(p)-'prosrc'" in block and "metadata IS DISTINCT FROM" in block
        result[key] = (before, after, definition.rstrip(";"))
    assert set(result) == EXPECTED
    assert sql.count("BEGIN;") == 1 and sql.rstrip().endswith("COMMIT;")
    assert "LOCK TABLE public.swl_live_games, public.swl_game_events IN ACCESS EXCLUSIVE MODE;" in sql
    return result

def main():
    original = BASE.read_bytes()
    assert hashlib.sha256(original).hexdigest() == EXPECTED_103, "PF103 altered"
    old = original_defs(original.decode())
    install = (HERE/"instalacion.sql").read_text()
    rollback = (HERE/"reversion.sql").read_text()
    a,b = patches(install),patches(rollback)
    for key in EXPECTED:
        assert a[key][0] == md5(old[key]), key
        assert a[key][:2] == (b[key][1],b[key][0]), key
        assert b[key][2] == old[key].rstrip(";"), key
    assert "PF104_HISTORICAL_EVENTS_REVERSION_BLOCKED" in rollback
    assert "'MIXED_BATTED'" in install and "'MIXED_BATTED'" in rollback
    for path in (HERE/"instalacion.sql",HERE/"reversion.sql"):
        print(path.name, hashlib.sha256(path.read_bytes()).hexdigest())
    print("OK: 8 body guards, 8 exact reversions, PF103 SHA intact; no database execution.")

if __name__ == "__main__":
    main()
