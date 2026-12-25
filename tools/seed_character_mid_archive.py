#!/usr/bin/env python3
"""Seed only the seven pre-pinned OROM avatars from the official MIT release.

The normal tools/fetch_character.py remains authoritative. This offline helper
does not change any pin, download anything, extract paths, build an APK or
modify unrelated game sources.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import stat
import tempfile
from zipfile import ZipFile

URL = "https://github.com/ch-bas/rocketbox-threejs/releases/download/v0.1.3/rocketbox-threejs-mid.zip"
ARCHIVE_BYTES = 107_382_880
ARCHIVE_SHA256 = "6b212909b4dc295462f95c3d6dd925f50e13116224373fec84e5a43d35b8ada7"
CONVERSION_COMMIT = "2ab4d4908ca0ec177dc9ff1c1b867de57c997c6f"
NAMES = {"player", "companion", "visitor", "manizha", "kamol", "nilufar", "firuz"}


def verify(project: Path, archive: Path) -> dict[str, bytes]:
    sources = json.loads((project / "assets/characters/sources.json").read_text())
    if (sources["conversion"]["repository"] != "ch-bas/rocketbox-threejs"
            or sources["conversion"]["commit"] != CONVERSION_COMMIT
            or sources["conversion"]["release"] != "v0.1.3"
            or sources["license"] != "MIT"):
        raise ValueError("Character source manifest is not the supported official release")
    if len(sources["models"]) != len(NAMES) or {e["name"] for e in sources["models"]} != NAMES:
        raise ValueError("Unexpected set of required avatar pins")
    if archive.stat().st_size != ARCHIVE_BYTES:
        raise ValueError("Official archive byte-count mismatch")
    with archive.open("rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != ARCHIVE_SHA256:
            raise ValueError("Official archive SHA256 mismatch")
    verified = {}
    with ZipFile(archive) as release:
        rows = release.infolist()
        seen = set()
        if len(rows) > 256 or sum(r.file_size for r in rows) > 160 * 1024 * 1024:
            raise ValueError("Archive exceeds original safe member bounds")
        for r in rows:
            n = r.filename
            path = PurePosixPath(n)
            mode = r.external_attr >> 16
            if (not n or path.is_absolute() or "\\" in n or ":" in n
                    or ".." in path.parts or stat.S_ISLNK(mode) or (r.flag_bits & 1)
                    or n in seen or (stat.S_IFMT(mode) and not stat.S_ISDIR(mode) and not stat.S_ISREG(mode))):
                raise ValueError(f"Unsafe or duplicate archive entry: {n!r}")
            seen.add(n)
        print(f"Official archive and {len(rows)} safe member paths verified")
        for pin in sources["models"]:
            name = pin["file"]
            if not name or name in verified or PurePosixPath(name).name != name:
                raise ValueError("Unexpected source file basename")
            matched = [r for r in rows if r.filename == name]
            if len(matched) != 1 or matched[0].is_dir() or matched[0].file_size != pin["bytes"]:
                raise ValueError(f"Wrong member size / missing member: {name}")
            with release.open(matched[0]) as f:
                data = f.read(pin["bytes"] + 1)
            if len(data) != pin["bytes"] or hashlib.sha256(data).hexdigest() != pin["sha256"]:
                raise ValueError(f"Original avatar pin mismatch: {name}")
            verified[name] = data
            print(f"{pin['name']} {name} {len(data)} {pin['sha256']}")
    return verified


def seed(project: Path, archive: Path) -> None:
    verified = verify(project, archive)
    cache = project / ".asset-cache/characters"
    if (project / ".asset-cache").is_symlink() or cache.is_symlink():
        raise ValueError("Refusing a symlinked cache directory")
    cache.mkdir(parents=True, exist_ok=True)
    for name, content in verified.items():
        with tempfile.NamedTemporaryFile(dir=cache, prefix=name + ".", suffix=".part", delete=False) as f:
            f.write(content)
            temp = Path(f.name)
        os.replace(temp, cache / name)
    print(f"{len(verified)}/7 exact source cache entries ready; use unchanged tools/fetch_character.py")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--verify-only", action="store_true", help="Check all original pins without writing cache files")
    args = parser.parse_args()
    if args.verify_only:
        verify(args.project.resolve(), args.archive.resolve())
    else:
        seed(args.project.resolve(), args.archive.resolve())
