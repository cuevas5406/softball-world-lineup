"""Genera SQL para revisión. No se conecta a PostgreSQL."""
import argparse
import hashlib
import re
from pathlib import Path

FOLDER = Path(__file__).resolve().parent
ROOT = FOLDER.parents[1]


def generate(mode):
    verified = []
    for entry in (FOLDER / "SHA256SUMS").read_text().splitlines():
        expected, relative = entry.split("  ", 1)
        raw = (ROOT / relative).read_bytes()
        if hashlib.sha256(raw).hexdigest() != expected:
            raise ValueError(f"Huella distinta: {relative}")
        if not relative.endswith(f"/{mode}.sql"):
            continue
        start, count_start = re.subn(r"(?im)^BEGIN;[ \t]*$", "", raw.decode(), count=1)
        body, count_end = re.subn(r"(?im)^COMMIT;[ \t]*\s*\Z", "", start, count=1)
        if count_start != 1 or count_end != 1:
            raise ValueError(f"Límite de transacción inesperado: {relative}")
        if re.search(r"(?im)^[ \t]*(BEGIN|COMMIT|ROLLBACK);[ \t]*$", body):
            raise ValueError(f"Control de transacción adicional: {relative}")
        verified.append(f"-- {relative}\n{body.strip()}")
    if len(verified) != 17:
        raise ValueError("Se esperaban 17 propuestas")
    if mode == "reversion":
        verified.reverse()
    return "\n\n".join(["BEGIN;", *verified, "COMMIT;"]) + "\n"


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("mode", choices=["instalacion", "reversion"])
    print(generate(cli.parse_args().mode), end="")
