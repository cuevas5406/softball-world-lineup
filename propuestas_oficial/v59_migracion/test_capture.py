"""Pruebas aisladas del exportador; todos los clientes PostgreSQL son simulados."""
import os, pathlib, subprocess, tempfile, unittest
SCRIPT = pathlib.Path(__file__).with_name("capture-lab-schema.sh")
LAB = "wgeziptdoabyicufnrfk"

class ExportSafety(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = pathlib.Path(self.temp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.out = self.root / "capture"
        self.log = self.root / "calls"
        self.env = dict(os.environ, PATH=str(self.bin)+":"+os.environ["PATH"],
                        PGHOST=f"db.{LAB}.supabase.co", PGUSER="postgres",
                        PGPORT="5432", PGDATABASE="postgres", FAKE_LOG=str(self.log),
                        FAKE_DATA="0", FAKE_RO="on")
        self.mock("pg_dump", '''
if [[ $1 == --version ]]; then echo 'pg_dump (PostgreSQL) 17.11'; exit 0; fi
[[ $PGSSLMODE == verify-full && $PGOPTIONS == *default_transaction_read_only=on* ]] || exit 78
[[ "$*" == *--schema-only* && "$*" == *--no-large-objects* ]] || exit 78
printf 'dump\n' >> "$FAKE_LOG"
for x in "$@"; do case "$x" in --file=*) printf archive > "${x#--file=}";; esac; done
''')
        self.mock("pg_restore", '''
printf 'restore-local\n' >> "$FAKE_LOG"
if [[ $1 == --list ]]; then
  if [[ $FAKE_DATA == 1 ]]; then echo '123; 0 123 TABLE DATA public teams postgres'; else echo '123; 1259 123 TABLE public teams postgres'; fi
elif [[ $1 == --file=* ]]; then printf 'CREATE TABLE placeholder ();\n' > "${1#--file=}"
else exit 78
fi
''')
        self.mock("psql", '''
printf 'psql\n' >> "$FAKE_LOG"
if [[ "$*" == *'SHOW transaction_read_only'* ]]; then echo "$FAKE_RO"; else
  [[ "$*" == *'TO STDOUT WITH CSV HEADER'* ]] || exit 78
  echo header
fi
''')
    def mock(self,name,body):
        f=self.bin/name
        f.write_text("#!/usr/bin/env bash\nset -euo pipefail\n"+body)
        f.chmod(0o700)
    def run_export(self,**patch):
        return subprocess.run(["bash", str(SCRIPT), str(self.out)], env=dict(self.env,**patch), capture_output=True,text=True)
    def test_reject_non_lab(self):
        r=self.run_export(PGHOST="db.not-lab.supabase.co")
        self.assertNotEqual(r.returncode,0)
        self.assertFalse(self.log.exists())
        self.assertFalse(self.out.exists())
    def test_reject_pooler_other_user(self):
        r=self.run_export(PGHOST="aws-0-us-east-1.pooler.supabase.com",PGUSER="postgres.other")
        self.assertNotEqual(r.returncode,0)
        self.assertFalse(self.log.exists())
    def test_reject_multiple_hosts(self):
        r=self.run_export(PGHOST="db.other.supabase.co,aws-0-us-east-1.pooler.supabase.com", PGUSER=f"postgres.{LAB}")
        self.assertNotEqual(r.returncode,0)
        self.assertFalse(self.log.exists())
    def test_reject_non_readonly_session(self):
        r=self.run_export(FAKE_RO="off")
        self.assertNotEqual(r.returncode,0)
        self.assertNotIn("dump", self.log.read_text())
    def test_reject_data_toc(self):
        r=self.run_export(FAKE_DATA="1")
        self.assertNotEqual(r.returncode,0)
        self.assertFalse((self.out/"stadiums-private.csv").exists())
    def test_capture_and_hashes(self):
        r=self.run_export()
        self.assertEqual(r.returncode,0,r.stderr)
        v=subprocess.run(["sha256sum","-c","SHA256SUMS"],cwd=self.out,capture_output=True,text=True)
        self.assertEqual(v.returncode,0,v.stderr)
        self.assertEqual(self.out.stat().st_mode & 0o777,0o700)
        self.assertTrue((self.out/"stadiums-private.csv").exists())
        self.assertNotEqual(self.run_export().returncode,0)
    def test_pooler_correct(self):
        r=self.run_export(PGHOST="aws-0-us-east-1.pooler.supabase.com",PGUSER=f"postgres.{LAB}")
        self.assertEqual(r.returncode,0,r.stderr)

if __name__ == "__main__":
    unittest.main()
