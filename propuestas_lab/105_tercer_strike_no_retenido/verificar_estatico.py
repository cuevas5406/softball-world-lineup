"""PF105 static verification only: never opens PostgreSQL."""
import hashlib,re
from pathlib import Path
folder=Path(__file__).resolve().parent
def read(path,digest):
    raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==digest,path
    return raw.decode()
old=read(folder.parent/"104_motor_batazos_mixtos"/"instalacion.sql","313b401339808efbdcf63f6b96a2655c6794043535ae002620dda7b76237b1c7")
install=read(folder/"instalacion.sql","474e5c8e42c1b5728a9680400fc2ef0a4917b9372cc55b072ecc2f3291529a4c")
revert=read(folder/"reversion.sql","85814c5f4e724cff8fc87d076b9efd6275ebe0e06fa3f5b9fb76fac10c7098c3")
def blocks(sql,tag):
    pattern=rf"DECLARE target regprocedure := '([^']+)'::regprocedure; metadata jsonb;\nBEGIN\n IF \(SELECT md5\(prosrc\) FROM pg_proc WHERE oid=target\) IS DISTINCT FROM '([a-f0-9]+)'[\s\S]*?EXECUTE \${tag}\$([\s\S]*?)\${tag}\$;\n IF \(SELECT md5\(prosrc\) FROM pg_proc WHERE oid=target\) IS DISTINCT FROM '([a-f0-9]+)'"
    out={}
    for name,before,definition,after in re.findall(pattern,sql):
        assert name not in out
        body=re.search(r"AS (\$\w+\$)(.*?)\1\s*$",definition,re.S|re.I)
        assert body and hashlib.md5(body[2].encode()).hexdigest()==after,name
        out[name]=(before,definition,after)
    return out
original=blocks(old,"pf104_new")
new=blocks(install,"pf105_new")
reverse=blocks(revert,"pf105_new")
assert len(original)==8 and len(new)==len(reverse)==5 and new.keys()==reverse.keys()
for name,(before,definition,after) in new.items():
    assert original[name][2]==before
    assert reverse[name]==(after,original[name][1],before)
assert "PF105_HISTORICAL_EVENTS_REVERSION_BLOCKED" in revert
assert install.rstrip().endswith("COMMIT;") and revert.rstrip().endswith("COMMIT;")
print("PF105_STATIC_OK: exact PF104 baseline and 5 inverse pairs; no SQL executed")
