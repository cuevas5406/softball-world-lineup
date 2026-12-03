"""Compare a candidate LAB APK with its V5.8 LAB baseline."""

import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile


IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".svg"}
BRAND = (
    "assets/flutter_assets/android/app/src/main/res/"
    "mipmap-xxxhdpi/ic_launcher.png"
)


def graphics(apk):
    with ZipFile(apk) as content:
        return {
            name: hashlib.sha256(content.read(name)).hexdigest()
            for name in content.namelist()
            if name.startswith("assets/flutter_assets/")
            and Path(name).suffix.lower() in IMAGE_SUFFIXES
        }


def compare(previous, candidate):
    old_graphics = graphics(previous)
    new_graphics = graphics(candidate)
    old_bytes = previous.stat().st_size
    new_bytes = candidate.stat().st_size
    return {
        "v58_apk_bytes": old_bytes,
        "v59_apk_bytes": new_bytes,
        "difference_bytes": new_bytes - old_bytes,
        "difference_percent": round((new_bytes - old_bytes) / old_bytes * 100, 3),
        "brand_sha256": new_graphics.get(BRAND),
        "missing_graphics": sorted(old_graphics.keys() - new_graphics.keys()),
        "changed_graphics": sorted(
            name for name in old_graphics.keys() & new_graphics.keys()
            if old_graphics[name] != new_graphics[name]
        ),
        "added_graphics": sorted(new_graphics.keys() - old_graphics.keys()),
    }


def compare_bundle(previous, bundle):
    """Verify the unsigned Flutter bundle against the original LAB APK."""
    old_graphics = graphics(previous)
    new_graphics = {
        name: hashlib.sha256((bundle / name.removeprefix("assets/flutter_assets/")).read_bytes()).hexdigest()
        for name in old_graphics
        if (bundle / name.removeprefix("assets/flutter_assets/")).is_file()
    }
    return {
        "brand_sha256": new_graphics.get(BRAND),
        "missing_graphics": sorted(old_graphics.keys() - new_graphics.keys()),
        "changed_graphics": sorted(
            name for name in new_graphics if new_graphics[name] != old_graphics[name]
        ),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("previous", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--bundle", action="store_true")
    args = parser.parse_args()
    compare_graphics = compare_bundle if args.bundle else compare
    report = compare_graphics(args.previous, args.candidate)
    print(json.dumps(report, indent=2))
    if not report["brand_sha256"] or report["missing_graphics"] or report["changed_graphics"]:
        parser.exit(1, "Faltan recursos gráficos de V5.8 o cambiaron sus archivos.\n")


if __name__ == "__main__":
    main()
