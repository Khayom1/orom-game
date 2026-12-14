#!/usr/bin/env python3
"""Inspect the actual archive; the test-only emulator ABI must be explicit."""
import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile


def inspect_apk(path: Path, expected_abi: str = "arm64-v8a") -> dict:
    with ZipFile(path) as apk:
        corrupted = apk.testzip()
        if corrupted is not None:
            raise ValueError(f"Corrupted APK member: {corrupted}")
        names = apk.namelist()
        if "AndroidManifest.xml" not in names:
            raise ValueError("Missing Android manifest")
        libraries = [name for name in names if name.startswith("lib/") and name.endswith(".so")]
        abis = {name.split("/")[1] for name in libraries}
        if abis != {expected_abi}:
            raise ValueError(f"Expected only {expected_abi}, found ABIs: {sorted(abis)}")
        if not any("godot" in name.lower() for name in libraries):
            raise ValueError("Missing native Godot runtime")
        machine = 183 if expected_abi == "arm64-v8a" else 62
        for library in libraries:
            with apk.open(library) as stream:
                header = stream.read(20)
            if len(header) < 20 or header[:6] != b"\x7fELF\x02\x01" or int.from_bytes(header[18:20], "little") != machine:
                raise ValueError(f"Native library is not a 64-bit {expected_abi} ELF: {library}")
        assets = [name for name in names if name.startswith("assets/")]
        if not assets:
            raise ValueError("No game assets packaged")
        if any(name.lower().endswith((".html", ".htm")) for name in assets):
            raise ValueError("Unexpected web document in native game")
    return {
        "file": path.name,
        "abi": expected_abi,
        "bytes": path.stat().st_size,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "native_libraries": libraries,
        "asset_count": len(assets),
        "purpose": "device_test" if expected_abi == "arm64-v8a" else "emulator_validation_only",
        "signature_check": "performed separately by apksigner",
        "device_performance_verified": False,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--abi", choices=("arm64-v8a", "x86_64"), default="arm64-v8a")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    result = inspect_apk(args.apk, args.abi)
    if args.report:
        args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(f"Native {args.abi} APK verified: {result['bytes'] / 1024**2:.1f} MiB")


if __name__ == "__main__":
    main()
