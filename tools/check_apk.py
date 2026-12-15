#!/usr/bin/env python3
"""Inspect the actual archive; the test-only emulator ABI must be explicit."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile


NOTICE_REQUIREMENTS = {
    "assets/vehicles/LICENSE.txt": (
        "OROM Sarband 4x4", "CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/",
        "not a licensed or dimensionally exact Toyota", "tools/build_vehicle.py",
    ),
    "assets/phone/LICENSE.txt": (
        "OROM original phone assets", "CC0 1.0", "https://creativecommons.org/publicdomain/zero/1.0/",
        "not an official Samsung model", "not recorded human performance",
    ),
    "assets/surfaces/distant_ridges.json": (
        '"license": "CC0-1.0"', '"creator": "OROM project"',
        "fictional; not a photographic replica of Sarband", '"sha256":',
    ),
    "assets/audio/speech.json": (
        "facebook/mms-tts-tgk", "Meta AI", "VITS synthesis",
        "https://creativecommons.org/licenses/by-nc/4.0/", "low/ask_01.ogg", "high/greet_01.ogg",
    ),
    "assets/characters/LICENSE-MICROSOFT.md": (
        "MIT License", "Copyright (c) 2020 Microsoft", "Permission is hereby granted",
        "The above copyright notice", 'THE SOFTWARE IS PROVIDED "AS IS"',
    ),
    "assets/characters/LICENSE-CONVERSION.md": (
        "MIT License", "Copyright (c) 2026 bassem chagra", "Permission is hereby granted",
        "The above copyright notice", 'THE SOFTWARE IS PROVIDED "AS IS"',
    ),
    "assets/characters/LICENSE-MESHOPTIMIZER.md": (
        "MIT License", "Arseny Kapoulkine", "Permission is hereby granted",
        "The above copyright notice", 'THE SOFTWARE IS PROVIDED "AS IS"',
    ),
    "assets/wildlife/LICENSE-Microsoft-Rocketbox.txt": (
        "MIT License", "Copyright (c) 2020 Microsoft", "Permission is hereby granted",
        "The above copyright notice", 'THE SOFTWARE IS PROVIDED "AS IS"',
    ),
    "assets/audio/NATURE-RECORDING-LICENSES.txt": (
        "Wind in sparren in het Vijlenerbos", "luc de bruijn", "CC BY 3.0",
        "https://creativecommons.org/licenses/by/3.0/", "Changes:",
        "Wind_in_sparren_in_het_Vijlenerbos_-_SoundCloud_-_luc_de_bruijn.ogg",
    ),
}


def inspect_notices(apk: ZipFile) -> list[dict]:
    """Check actual shipped text, not a manifest that merely names the license."""
    notices = []
    for resource_path, required_text in NOTICE_REQUIREMENTS.items():
        # Godot maps res://assets/... to assets/assets/... in its Android ZIP.
        member = "assets/" + resource_path
        try:
            content = apk.read(member)
        except KeyError as error:
            raise ValueError(f"Missing packaged license notice: {resource_path}") from error
        try:
            text = content.decode("utf-8-sig")
        except UnicodeDecodeError as error:
            raise ValueError(f"License notice is not readable UTF-8: {resource_path}") from error
        for phrase in required_text:
            if phrase not in text:
                raise ValueError(f"Incomplete packaged license/attribution in {resource_path}: missing {phrase!r}")
        notices.append({"resource": "res://" + resource_path, "apk_member": member,
                        "bytes": len(content), "sha256": hashlib.sha256(content).hexdigest()})
    return notices


def inspect_apk(path: Path, expected_abi: str = "arm64-v8a", require_notices: bool = False,
                source_commit: str | None = None) -> dict:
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
        notices = inspect_notices(apk) if require_notices else []
        build_info = None
        if source_commit is not None:
            if not re.fullmatch(r"[0-9a-f]{40}", source_commit):
                raise ValueError("Expected source commit must be a full lowercase Git SHA")
            try:
                build_info = json.loads(apk.read("assets/assets/build_info.json"))
            except (KeyError, ValueError, UnicodeDecodeError) as error:
                raise ValueError("Missing or invalid packaged source commit provenance") from error
            if not isinstance(build_info, dict) or build_info.get("source_commit") != source_commit:
                raise ValueError("Packaged source commit does not match the requested source commit")
            if build_info.get("build_kind") != "development" or not build_info.get("version"):
                raise ValueError("Packaged build identity lacks version or development status")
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
        "license_notice_check_required": require_notices,
        "packaged_license_notices": notices,
        "packaged_build_info": build_info,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--abi", choices=("arm64-v8a", "x86_64"), default="arm64-v8a")
    parser.add_argument("--report", type=Path)
    parser.add_argument("--require-notices", action="store_true",
                        help="Require actual packaged original-asset, Rocketbox, speech and recording license notices")
    parser.add_argument("--source-commit", help="Require matching full Git SHA inside the actual APK")
    args = parser.parse_args()
    result = inspect_apk(args.apk, args.abi, args.require_notices, args.source_commit)
    if args.report:
        args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(f"Native {args.abi} APK verified: {result['bytes'] / 1024**2:.1f} MiB")
    if args.require_notices:
        print(f"Offline license notices verified in APK: {len(result['packaged_license_notices'])}")


if __name__ == "__main__":
    main()
