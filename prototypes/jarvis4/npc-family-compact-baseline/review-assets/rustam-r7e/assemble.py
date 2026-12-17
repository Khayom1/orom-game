#!/usr/bin/env python3
"""Restore and verify the two parts of the review ZIP without opening Blender."""
from pathlib import Path
from hashlib import sha256
import io
import json
from zipfile import ZipFile

root = Path(__file__).resolve().parent
m = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
def checked(data, spec):
    if len(data) != spec["size"] or sha256(data).hexdigest() != spec["sha256"]:
        raise SystemExit("Size or SHA-256 mismatch: " + spec["name"])
    return data
data = checked(b"".join(checked((root / v["name"]).read_bytes(), v) for v in m["parts"]), m["archive"])
with ZipFile(io.BytesIO(data)) as archive:
    if archive.namelist() != [m["entry"]["name"]]:
        raise SystemExit("Unexpected members")
    checked(archive.read(m["entry"]["name"]), m["entry"])
target = root / m["archive"]["name"]
if target.exists():
    checked(target.read_bytes(), m["archive"])
else:
    with target.open("xb") as dest:
        dest.write(data)
print(f"Verified {target.name} ({target.stat().st_size:,} bytes)")
