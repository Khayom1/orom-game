#!/usr/bin/env python3
"""Offline verification of the candidate transport handoff. No engine or file writes."""
import hashlib
import json
from pathlib import Path, PurePosixPath
import sys

STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
ROOTS = {
    "fleet-v3.2": "d038a750068b941d572aed6500a676564ef0d4ead3349008f42eec761d45677b",
    "traction-source": "aa71df34c67793dc1520b5d9251ce6249eccf9998eb30f24b4313bb379dfee3d",
}
def sha(data):
    return hashlib.sha256(data).hexdigest()

def verified(root, manifest_digest):
    if root.is_symlink() or not root.is_dir():
        raise ValueError("nonregular lane root")
    m = root / "freeze-manifest.json"
    if m.is_symlink():
        raise ValueError("manifest symlink")
    b = m.read_bytes()
    if sha(b) != manifest_digest:
        raise ValueError("manifest changed")
    data = json.loads(b)
    if data["stock"] != STOCK or data.get("tree", data.get("stock_tree")) != TREE:
        raise ValueError("stock preimage differs")
    if data.get("native_admission") or data.get("engine_or_native_run"):
        raise ValueError("not a detached source freeze")
    files = data["files"]
    for name, row in sorted(files.items()):
        p = PurePosixPath(name)
        if p.is_absolute() or ".." in p.parts or str(p) != name:
            raise ValueError("noncanonical name")
        q = root
        for part in p.parts:
            q /= part
            if q.is_symlink():
                raise ValueError("nonregular path")
        raw = q.read_bytes()
        if len(raw) != row["bytes"] or sha(raw) != row["sha256"]:
            raise ValueError("frozen file differs: " + name)
    listed = sorted(p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file() or p.is_symlink())
    if listed != sorted([*files, "freeze-manifest.json"]):
        raise ValueError("unlisted path")
    return {k: v["sha256"] for k, v in sorted(files.items())}

def main():
    root = Path(sys.argv[1]) if len(sys.argv) == 2 else Path(__file__).resolve().parent
    outputs = {lane: verified(root / lane, h) for lane, h in ROOTS.items()}
    print(json.dumps({"stock": STOCK, "tree": TREE, "lanes": outputs, "stock_approval": False,
                      "native_approval": False, "transfer_effected": False}, sort_keys=True, indent=2))

if __name__ == "__main__":
    main()
