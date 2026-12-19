#!/usr/bin/env python3
"""Inspect the actual archive; the test-only emulator ABI must be explicit."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from collections import Counter
from zipfile import ZipFile


NOTICE_REQUIREMENTS = {
    "assets/audio/fauna/LICENSE.txt": (
        "OROM original pasture audio", "CC0 1.0 Universal",
        "https://creativecommons.org/publicdomain/zero/1.0/",
        "original deterministic", "no third-party recording",
        "not represented as", "tools/fauna_quality_audio.py",
    ),
    "assets/vehicles/instruments/LICENSE.txt": (
        "OROM original calibrated vehicle instrument artwork", "CC0 1.0 Universal",
        "https://creativecommons.org/publicdomain/zero/1.0/", "original vector paths",
        "not\na licensed or exact Toyota instrument cluster",
    ),
    "assets/rural_fauna/LICENSE.txt": (
        "OROM original rural fauna asset", "CC0 1.0 Universal",
        "https://creativecommons.org/publicdomain/zero/1.0/", "No third-party model",
    ),
    "assets/rural/LICENSE.txt": (
        "OROM original rural world art", "CC0 1.0 Universal",
        "https://creativecommons.org/publicdomain/zero/1.0/", "not relicensed",
        "fictional Tajik-inspired district",
    ),
    "assets/rural_vehicle/LICENSE.txt": (
        "CC0", "https://creativecommons.org/publicdomain/zero/1.0/",
    ),
    "assets/settlement/manifest.json": (
        '"license": "CC0-1.0"', "https://creativecommons.org/publicdomain/zero/1.0/",
        "Generator code retains the repository code license", "game/settlement.gd",
        "not photogrammetry", '"sha256":',
    ),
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


def parse_command_line(data: bytes) -> list[str]:
    """Read Godot's actual assets/_cl_ format, rejecting truncated arguments.

    Godot 4.6.3 intentionally discards command_line_params intent extras sent to
    exported activities. The disposable QA APK must therefore carry its trusted
    user argument in the APK, and the delivered ARM64 APK must not carry it.
    """
    if len(data) < 4:
        raise ValueError("Missing or truncated packaged Godot command line")
    count = int.from_bytes(data[:4], "little")
    if count > 1024:
        raise ValueError("Invalid packaged Godot command line count")
    offset = 4
    arguments = []
    for _ in range(count):
        if offset + 4 > len(data):
            raise ValueError("Truncated packaged Godot command line length")
        length = int.from_bytes(data[offset:offset + 4], "little")
        offset += 4
        if length > 65535 or offset + length > len(data):
            raise ValueError("Invalid packaged Godot command line argument length")
        try:
            arguments.append(data[offset:offset + length].decode("utf-8"))
        except UnicodeDecodeError as error:
            raise ValueError("Packaged Godot command line is not UTF-8") from error
        offset += length
    if offset != len(data):
        raise ValueError("Unexpected trailing packaged Godot command line bytes")
    return arguments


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


def inspect_district_fleet(apk: ZipFile, abi: str, root: Path) -> dict:
    """Compare shipped 0.5.8 fleet assets with the checkout used to build it."""
    expected = {"opel_astra_g": 2, "toyota_corolla_s_2012": 2}
    names = set(apk.namelist())

    def checked(source: str) -> bytes:
        member = "assets/" + source
        if apk.namelist().count(member) != 1:
            raise ValueError("Missing or duplicate district resource: " + source)
        actual = apk.read(member)
        if actual != (root / source).read_bytes():
            raise ValueError("Wrong or stale district resource: " + source)
        return actual

    roster = json.loads(checked("game/yozgand/district_fleet_roster.json"))["vehicles"]
    if Counter(row["model_key"] for row in roster) != expected or len({row["instance_id"] for row in roster}) != 4:
        raise ValueError("Wrong district fleet or repeated vehicle ID")
    bank = "assets/yozgand_fleet/"
    idx = json.loads(checked(bank + "art_index.json"))["models"]
    if set(idx) != set(expected):
        raise ValueError("Wrong district art families")
    packs = set()
    for family, prefix in (("opel_astra_g", "astra"), ("toyota_corolla_s_2012", "corolla")):
        for n, lod in ((1, "premium_near"), (2, "premium_far")):
            entry = idx[family]["files"][lod]
            source = bank + prefix + "_lod" + str(n) + ".orom"
            if source != bank + entry["file"] or len(checked(source)) != entry["packed"]:
                raise ValueError("Missing or incorrect LOD: " + source)
            packs.add("assets/" + source)
    if {member for member in names if member.startswith("assets/" + bank) and member.endswith(".orom")} != packs:
        raise ValueError("A retired district vehicle model was included")
    # Compiled scene resources may be redirected by Godot. Follow that remap to
    # the actual compiled file, not just the scene entry's name in the APK.
    scene = "assets/game/yozgand/district_main.tscn"
    if scene not in names:
        remap = apk.read(scene + ".remap").decode("utf-8-sig")
        target = re.search(r'^path="res://([^"]+)"', remap, re.MULTILINE)
        if target is None or "assets/" + target[1] not in names:
            raise ValueError("Missing compiled district launch scene")
    ext = "assets/addons/webrtc_native/webrtc_native.gdextension"
    if ext not in names:
        raise ValueError("Missing WebRTC extension descriptor")
    platform_dir = "lib/" + abi + "/"
    plugins = [n for n in names if n.startswith(platform_dir) and "webrtc_native" in n and n.endswith(".so")]
    if len(plugins) != 1:
        raise ValueError("Missing or duplicated WebRTC native library for " + abi)
    return {"fleet": expected, "shared_packs": sorted(packs), "webrtc_library": plugins[0],
            "scope": "APK resource inspection only, not a phone launch or internet connection"}


def inspect_apk(path: Path, expected_abi: str = "arm64-v8a", require_notices: bool = False,
                source_commit: str | None = None, require_android_test: bool = False, require_district_fleet: bool = False) -> dict:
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
        # An observed import exited successfully but produced all-zero CTEX
        # headers. Catch that concrete corruption in the delivered archive too;
        # this supplements the retained actual native-render evidence.
        imported_textures = []
        for name in names:
            if not (name.startswith("assets/.godot/imported/") and name.endswith(".ctex")):
                continue
            info = apk.getinfo(name)
            with apk.open(name) as stream:
                header = stream.read(32)
            if info.file_size < 64 or len(header) < 32 or header[:4] != b"GST2":
                raise ValueError(f"Corrupt packaged Godot4 texture header: {name}")
            imported_textures.append({"member": name, "bytes": info.file_size})
        try:
            command_line = parse_command_line(apk.read("assets/_cl_"))
        except KeyError as error:
            raise ValueError("Missing packaged Godot command line") from error
        if require_android_test:
            if expected_abi != "x86_64":
                raise ValueError("Android QA launch arguments are allowed only in the explicit x86_64 validation APK")
            if (command_line.count("--android-test") != 1 or command_line.count("--") != 1
                    or command_line.index("--android-test") != command_line.index("--") + 1):
                raise ValueError("QA APK must embed exact '-- --android-test' user arguments; exported launcher extras are ignored")
        elif "--android-test" in command_line:
            raise ValueError("Delivered APK must not embed Android QA diagnostics arguments")
        district = inspect_district_fleet(apk, expected_abi, Path(__file__).resolve().parents[1]) if require_district_fleet else None
        notices = inspect_notices(apk) if require_notices else []
        if require_notices and not imported_textures:
            raise ValueError("No actual Godot4 imported textures in delivered game")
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
        "district_fleet": district,
        "abi": expected_abi,
        "bytes": path.stat().st_size,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "native_libraries": libraries,
        "asset_count": len(assets),
        "imported_texture_header_count": len(imported_textures),
        "purpose": "device_test" if expected_abi == "arm64-v8a" else "emulator_validation_only",
        "signature_check": "performed separately by apksigner",
        "device_performance_verified": False,
        "license_notice_check_required": require_notices,
        "packaged_license_notices": notices,
        "packaged_build_info": build_info,
        "packaged_command_line": command_line,
        "android_test_argument_required": require_android_test,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--abi", choices=("arm64-v8a", "x86_64"), default="arm64-v8a")
    parser.add_argument("--report", type=Path)
    parser.add_argument("--require-notices", action="store_true",
                        help="Require actual packaged original-asset, Rocketbox, speech and recording license notices")
    parser.add_argument("--source-commit", help="Require matching full Git SHA inside the actual APK")
    parser.add_argument("--require-android-test", action="store_true",
                        help="Require trusted '-- --android-test' arguments in the disposable x86_64 QA APK")
    parser.add_argument("--require-district-fleet", action="store_true",
                        help="Validate the 0.5.8 mixed fleet, game launch scene, and native transport in the installed ABI")
    args = parser.parse_args()
    result = inspect_apk(args.apk, args.abi, args.require_notices, args.source_commit, args.require_android_test, args.require_district_fleet)
    if args.report:
        args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(f"Native {args.abi} APK verified: {result['bytes'] / 1024**2:.1f} MiB")
    if args.require_notices:
        print(f"Offline license notices verified in APK: {len(result['packaged_license_notices'])}")


if __name__ == "__main__":
    main()
