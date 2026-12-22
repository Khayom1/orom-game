"""Inspect actual Godot APK import targets for the reviewed quality assets.

Manifest entries alone cannot prove that a dynamically loaded sound or atlas
was exported. This checks the shipped remap, concrete compiled resource bytes
and runtime type. Native decoder/mixer/render gates remain separately required.
"""
from __future__ import annotations

import configparser
import hashlib
import json
from pathlib import PurePosixPath
import re
from zipfile import ZipFile
from pathlib import Path


FAUNA_SAMPLES = tuple(f"{kind}_{index}.wav" for kind in
                      ("bleat", "hoof_ground", "hoof_hard") for index in range(3))


def _read(apk: ZipFile, member: str) -> bytes:
    if apk.namelist().count(member) != 1:
        raise ValueError(f"Missing or ambiguous packaged asset: {member}")
    return apk.read(member)


def imported_asset(apk: ZipFile, resource: str, importer: str, resource_type: str,
                   extension: str, magic: tuple[bytes, ...]) -> dict:
    """Resolve only the exact Android import, without executing configuration."""
    remap_member = "assets/" + resource + ".import"
    raw = _read(apk, remap_member)
    try:
        text = raw.rstrip(b"\0").decode("utf-8-sig")
        config = configparser.RawConfigParser(interpolation=None, strict=True)
        config.read_string(text)
        values = config["remap"]
        actual_importer = json.loads(values["importer"])
        actual_type = json.loads(values["type"])
        path = json.loads(values["path"])
    except (UnicodeError, ValueError, KeyError, configparser.Error) as error:
        raise ValueError(f"Invalid packaged import remap: {resource}") from error
    if actual_importer != importer or actual_type != resource_type:
        raise ValueError(f"Wrong packaged runtime type/importer: {resource}")
    # Godot's cache key is generated from the source resource path. The
    # destination must remain inside its own named import, not another sound.
    name = PurePosixPath(resource).name
    expected = r"res://\.godot/imported/" + re.escape(name) + r"-[0-9a-f]{32}\." + re.escape(extension)
    if not isinstance(path, str) or re.fullmatch(expected, path) is None:
        raise ValueError(f"Unexpected packaged import destination: {resource}")
    member = "assets/" + path.removeprefix("res://")
    data = _read(apk, member)
    if len(data) < 64 or data[:4] not in magic:
        raise ValueError(f"Corrupt or empty packaged imported resource: {resource}")
    return {"resource": "res://" + resource, "runtime_type": actual_type,
            "remap_member": remap_member, "remap_sha256": hashlib.sha256(raw).hexdigest(),
            "member": member, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "header": data[:4].decode("ascii"),
            "scope": "Import mapping and real compiled bytes/header; native decoding is a separate gate."}


def _manifest(apk: ZipFile, path: str) -> dict:
    try:
        value = json.loads(_read(apk, "assets/" + path))
    except (UnicodeError, ValueError) as error:
        raise ValueError(f"Invalid packaged asset manifest: {path}") from error
    if not isinstance(value, dict) or value.get("license") != "CC0-1.0":
        raise ValueError(f"Unexpected packaged asset license: {path}")
    return value


def fauna_audio(apk: ZipFile) -> list[dict]:
    manifest = _manifest(apk, "assets/audio/fauna/manifest.json")
    entries = manifest.get("samples")
    if (manifest.get("sample_count") != 9 or not isinstance(entries, list)
            or len(entries) != 9 or not all(isinstance(row, dict) for row in entries)
            or {row.get("file") for row in entries} != set(FAUNA_SAMPLES)):
        raise ValueError("Fauna manifest must name all nine distinct authored samples")
    results = []
    for entry in entries:
        if (entry.get("channels") != 1 or entry.get("sample_rate") != 24000
                or entry.get("bits_per_sample") != 16 or entry.get("loop") is not False
                or not isinstance(entry.get("sha256"), str)
                or re.fullmatch(r"[0-9a-f]{64}", entry["sha256"]) is None):
            raise ValueError("Fauna source sample metadata differs from the reviewed asset contract")
        result = imported_asset(apk, "assets/audio/fauna/" + entry["file"],
                                "wav", "AudioStreamWAV", "sample", (b"RSRC", b"RSCC"))
        result["source_sha256"] = entry["sha256"]
        results.append(result)
    return results


def cabin_instruments(apk: ZipFile) -> dict:
    manifest = _manifest(apk, "assets/vehicles/instruments/manifest.json")
    if (manifest.get("file") != "dial_faces.svg" or manifest.get("size_px") != [512, 256]
            or not isinstance(manifest.get("sha256"), str)
            or re.fullmatch(r"[0-9a-f]{64}", manifest["sha256"]) is None):
        raise ValueError("Instrument atlas metadata differs from the reviewed asset contract")
    result = imported_asset(apk, "assets/vehicles/instruments/dial_faces.svg",
                            "texture", "CompressedTexture2D", "ctex", (b"GST2",))
    result["source_sha256"] = manifest["sha256"]
    result["native_mipmap_acceptance_required"] = True
    return result


def inspect_quality_assets(path: Path, *, require_fauna: bool = False) -> dict:
    with ZipFile(path) as apk:
        result = {"cabin_instruments": cabin_instruments(apk)}
        if require_fauna:
            result["fauna_audio"] = fauna_audio(apk)
    return result


def main() -> None:
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--fauna", action="store_true", help="Also require every authored fauna sound")
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    result = inspect_quality_assets(args.apk, require_fauna=args.fauna)
    args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("OROM_QUALITY_ASSETS_APK_OK", len(result))


if __name__ == "__main__":
    main()
