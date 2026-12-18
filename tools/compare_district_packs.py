#!/usr/bin/env python3
"""Compare unencrypted Godot 4.6 standalone PCKs, including payload hashes."""
import argparse
import hashlib
import json
import struct
from pathlib import Path


def read_pack(path: Path) -> dict:
    size = path.stat().st_size
    entries = {}
    with path.open("rb") as f:
        magic, version, _, _, _, flags, base, index = struct.unpack("<4sIIIIIQQ", f.read(40))
        if magic != b"GDPC" or version != 3 or flags != 2 or not (40 <= base < index < size):
            raise ValueError(f"{path}: unsupported standalone PCK")
        f.seek(index)
        n, = struct.unpack("<I", f.read(4))
        if n > 100_000:
            raise ValueError("invalid PCK entry count")
        for _ in range(n):
            name_size, = struct.unpack("<I", f.read(4))
            if not 0 < name_size <= 16_384:
                raise ValueError("invalid PCK entry path length")
            name = f.read(name_size).rstrip(b"\0 ").decode("utf-8")
            relative, length, md5, entry_flags = struct.unpack("<QQ16sI", f.read(36))
            begin = base + relative
            if name in entries or entry_flags or not base <= begin <= begin + length <= index:
                raise ValueError(f"invalid PCK entry: {name}")
            previous = f.tell()
            f.seek(begin)
            data = f.read(length)
            if hashlib.md5(data).digest() != md5:
                raise ValueError(f"invalid PCK checksum: {name}")
            entries[name] = {"bytes": length, "sha256": hashlib.sha256(data).hexdigest()}
            f.seek(previous)
    return {"bytes": size, "entries": entries}


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("before", type=Path)
    p.add_argument("after", type=Path)
    args = p.parse_args()
    before = read_pack(args.before)
    after = read_pack(args.after)
    a, b = before["entries"], after["entries"]
    removed = {name: a[name] for name in sorted(a.keys() - b.keys())}
    added = {name: b[name] for name in sorted(b.keys() - a.keys())}
    changed = {name: [a[name], b[name]] for name in sorted(a.keys() & b.keys()) if a[name] != b[name]}
    print(json.dumps({
        "before_bytes": before["bytes"], "after_bytes": after["bytes"],
        "saved_bytes": before["bytes"] - after["bytes"],
        "before_files": len(a), "after_files": len(b),
        "unchanged_files": len(a.keys() & b.keys()) - len(changed),
        "removed": removed, "added": added, "changed": changed,
    }, indent=2))


if __name__ == "__main__":
    main()
