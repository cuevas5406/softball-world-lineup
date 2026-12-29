"""Synthetic local PostgreSQL only. Never run against LAB or production."""
import os
import subprocess
import time
from pathlib import Path
from tempfile import TemporaryDirectory

assert os.environ.get("PGHOST") == "127.0.0.1"
assert os.environ.get("PGDATABASE") == "swl_photo_fixture"
actor = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
player = "11111111-1111-4111-8111-111111111111"
private = lambda n: f"{actor}/{n}.jpg"
public = lambda n: f"sports/{player}/00000000-0000-4000-8000-00000000001{n}.jpg"
role = f"SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','{actor}',false);"
cmd = ["psql", "-X", "-v", "ON_ERROR_STOP=1"]
with TemporaryDirectory() as directory:
    path = Path(directory)
    winner = path / "winner.sql"
    winner.write_text(f"BEGIN;\n{role}\nSELECT public.swl_v59_set_my_unified_photo('{private(4)}','{private(5)}','{public(3)}','{public(4)}');\nSELECT pg_sleep(3);\nCOMMIT;\n")
    log = path / "winner.log"
    with log.open("w") as out:
        process = subprocess.Popen(cmd + ["-f", str(winner)], stdout=out, stderr=subprocess.STDOUT)
        try:
            for _ in range(60):
                if public(4) in log.read_text():
                    break
                if process.poll() is not None:
                    raise AssertionError(log.read_text())
                time.sleep(0.05)
            else:
                raise AssertionError("winner did not acquire and mutate")
            stale = path / "stale.sql"
            stale.write_text(f"\\set VERBOSITY verbose\n{role}\nSELECT public.swl_v59_set_my_unified_photo('{private(4)}','{private(6)}','{public(3)}','{public(5)}');\n")
            loser = subprocess.run(cmd + ["-f", str(stale)], capture_output=True, text=True, timeout=15)
            assert loser.returncode and "40001: SWL_UNIFIED_PHOTO_CONFLICT" in loser.stderr, loser.stderr
            assert process.wait(timeout=15) == 0, log.read_text()
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=5)
subprocess.run(cmd + ["-c", f"SELECT public.test_assert((SELECT photo_path FROM swl_private.player_identity WHERE account_id='{actor}')='{private(5)}' AND (SELECT object_path FROM swl_private.v59_sports_photo WHERE player_id='{player}')='{public(4)}','concurrent winner retains both paths');"], check=True)
print("PASS: concurrent stale unified request denied")
