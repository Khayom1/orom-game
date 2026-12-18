#!/usr/bin/env python3
"""Materialize only the verified upstream Android ARM64 / Linux x86_64 add-on."""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import struct
import tempfile
from urllib.request import Request, urlopen
from zipfile import ZipFile

VERSION = "1.2.2-stable"
ARCHIVE_SHA = "98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5"
ARCHIVE_SIZE = 37_011_928
URL = f"https://github.com/godotengine/webrtc-native/releases/download/{VERSION}/godot-extension-webrtc_native.zip"
ADDON = "addons/webrtc_native"
MACHINES = {"android": 183, "linux": 62}
LINUX = (f"lib/libwebrtc_native.linux.template_{mode}.x86_64.so" for mode in ("debug", "release"))
ANDROID = (f"lib/libwebrtc_native.android.template_{mode}.arm64.so" for mode in ("debug", "release"))
FILES = ("webrtc_native.gdextension", *LINUX, *ANDROID,
         "LICENSE.webrtc-native", "LICENSE.libdatachannel", "LICENSE.usrsctp",
         "LICENSE.libsrtp", "LICENSE.plog", "LICENSE.mbedtls", "LICENSE.libjuice")


def check_elf(blob: bytes, platform: str) -> None:
    if blob[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", blob, 18)[0] != MACHINES[platform]:
        raise ValueError(f"Unexpected {platform} library format")
    table, = struct.unpack_from("<Q", blob, 32)
    size, count = struct.unpack_from("<HH", blob, 54)
    if size < 56 or table + count * size > len(blob):
        raise ValueError("Invalid ELF program header table")
    loads = []
    for i in range(count):
        offset = table + size * i
        kind, = struct.unpack_from("<I", blob, offset)
        if kind == 1:  # PT_LOAD
            address, start = struct.unpack_from("<QQ", blob, offset + 8)
            align, = struct.unpack_from("<Q", blob, offset + 48)
            loads.append((address, start, align))
    if not loads or (platform == "android" and
                     any(align < 0x4000 or address % 0x4000 != start % 0x4000
                         for address, start, align in loads)):
        raise ValueError("Android ELF is not 16 KiB aligned")


def verified(path: Path) -> None:
    if path.stat().st_size != ARCHIVE_SIZE:
        raise ValueError("Unexpected release archive size")
    with path.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != ARCHIVE_SHA:
            raise ValueError("Unexpected release archive checksum")


def download(path: Path) -> None:
    with urlopen(Request(URL, headers={"User-Agent":"OROM pinned build dependency"}), timeout=30) as source:
        with path.open("wb") as output:
            remaining = ARCHIVE_SIZE + 1
            while remaining > 0 and (chunk := source.read(min(remaining, 1 << 20))):
                output.write(chunk)
                remaining -= len(chunk)


def install(path: Path, project: Path) -> None:
    verified(path)
    target = (project.resolve() / ADDON)
    with ZipFile(path) as bundle:
        assert len(bundle.namelist()) == len(set(bundle.namelist())), "Duplicate archive paths"
        checked = {}
        for rel in FILES:
            data = bundle.read(f"{ADDON}/{rel}")
            if rel.startswith("lib/"):
                check_elf(data, "android" if ".android." in rel else "linux")
            checked[rel] = data
    for rel, data in checked.items():
        path = target / rel
        if not path.resolve().is_relative_to(project.resolve()):
            raise ValueError("Addon destination is outside the project")
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
            temporary.write(data)
            replacement = Path(temporary.name)
        replacement.replace(path)
    print(f"Verified {VERSION}: {len(checked)} pinned files; both Android ELFs pass 16 KiB alignment")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--archive", type=Path, help="Use an already downloaded archive")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    if args.archive:
        install(args.archive, args.project)
    else:
        with tempfile.TemporaryDirectory() as scratch:
            archive = Path(scratch) / "upstream.zip"
            download(archive)
            install(archive, args.project)


if __name__ == "__main__":
    main()
