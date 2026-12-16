#!/usr/bin/env python3
"""Non-destructive preflight for upgrades from the accepted OROM code16 APK.

Requires actual apksigner/aapt2 outputs for binary mode. A passing inspection
is not an install, migration, release decision, or physical-device test.
"""
from __future__ import annotations

import argparse
import configparser
import hashlib
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys
from zipfile import BadZipFile

from check_apk import inspect_apk
from check_development_signing import EXPECTED_CERTIFICATE_SHA256

BASELINE_CODE = 16
BASELINE_COMMIT = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
BASELINE_APK_SHA256 = "6500525412914af9fd29e523c77872142275a533bb189ab1bf9e364b8596239f"
PACKAGE = "com.orom.stillwaters"
ABI = "arm64-v8a"
ALLOWED_PERMISSIONS = {"android.permission.INTERNET", "android.permission.RECORD_AUDIO"}


def require(value, message):
    if not value:
        raise ValueError(message)


def adb_free_command(argv, phase):
    result = subprocess.run([str(a) for a in argv], capture_output=True, text=True, timeout=45, check=False)
    require(result.returncode == 0, f"{phase} refused or failed (exit {result.returncode})")
    require(len(result.stdout) <= 256_000, f"Oversized {phase} witness")
    return result.stdout


def parse_preset(text):
    cfg = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=True)
    cfg.optionxform = str
    cfg.read_string(text)
    require(not cfg.defaults(), "Inherited Android export defaults are not supported")
    android = [n for n in cfg.sections() if re.fullmatch(r"preset\.\d+", n)
               and cfg[n].get("name") == '"Android"' and cfg[n].get("platform") == '"Android"']
    require(len(android) == 1 and android[0] + ".options" in cfg, "Missing unique native Android export")
    options = cfg[android[0] + ".options"]
    code_raw = options.get("version/code", "")
    require(re.fullmatch(r"[1-9]\d{0,9}", code_raw), "Invalid Android version code")
    code = int(code_raw)
    require(code < 2**31, "Android version code outside valid int32")
    version = json.loads(options.get("version/name", "null"))
    require(isinstance(version, str) and 0 < len(version) <= 80, "Invalid version name")
    require(options.get("package/unique_name") == json.dumps(PACKAGE), "Android application ID changed")
    expected_arches = {"architectures/" + name for name in ("armeabi-v7a", ABI, "x86", "x86_64")}
    require({k for k in options if k.startswith("architectures/")} == expected_arches
            and all(options[k] == ("true" if k.endswith("/" + ABI) else "false") for k in expected_arches),
            "Android preset no longer exports only ARM64-v8a")
    require(options.get("package/signed") == "true", "Android export is not declared signed")
    return {"code": code, "version": version, "package": PACKAGE, "abi": ABI}


def read_preset(repo, commit):
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "Provide an exact source commit")
    return parse_preset(adb_free_command(["git", "-C", repo, "show", f"{commit}:export_presets.cfg"],
                                        "Read exact Android preset"))


def accept_version(preset):
    require(preset["code"] > BASELINE_CODE,
            f'Candidate versionCode {preset["code"]} is not above installed code16')


def verify_badging(badging, permissions, expected):
    package_rows = re.findall(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging, re.M)
    require(package_rows == [(PACKAGE, str(expected["code"]), expected["version"])],
            "APK app ID, version code or version name differs from exact preset")
    abis = re.findall(r"^native-code:(.+)$", badging, re.M)
    require(len(abis) == 1 and shlex.split(abis[0]) == [ABI], "Actual APK is not exclusive ARM64-v8a")
    actual = re.findall(r"^uses-permission(?:-sdk-\d+)?: name='([^']+)'", permissions, re.M)
    require(len(actual) == len(set(actual)) and set(actual) == ALLOWED_PERMISSIONS,
            "Unexpected permissions or duplicate declaration in APK")
    return sorted(actual)


def verify_signature(verified_verbose):
    identities = re.findall(r"^Signer #\d+ certificate SHA-256 digest:\s*([0-9a-f]{64})\s*$",
                            verified_verbose, re.M)
    require(identities == [EXPECTED_CERTIFICATE_SHA256],
            "APK signer differs from accepted code16 signer; never replace the key or require uninstall")
    for scheme in (2, 3):
        require(re.search(rf"^Verified using v{scheme} scheme \(APK Signature Scheme v{scheme}\): true\s*$",
                          verified_verbose, re.M), f"APK signing scheme v{scheme} verification must pass")
    return identities[0]


def file_sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--source-commit", required=True)
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--aapt2", type=Path)
    parser.add_argument("--apksigner", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    proof = {"scope": "Android upgrade metadata and development signature only; install, preserve/restore user data and Galaxy A35 are not verified.",
             "baseline_code": BASELINE_CODE, "baseline_source": BASELINE_COMMIT,
             "baseline_apk_sha256": BASELINE_APK_SHA256, "source_commit": args.source_commit,
             "passed": False, "binary_checked": False}
    try:
        require(all(k is None for k in (args.apk, args.aapt2, args.apksigner))
                or all(k is not None for k in (args.apk, args.aapt2, args.apksigner)),
                "Specify APK, official aapt2 and official apksigner together")
        expected = read_preset(args.repo, args.source_commit)
        proof["selected_preset"] = expected
        accept_version(expected)
        if args.apk is not None:
            digest = file_sha(args.apk)
            artifact = inspect_apk(args.apk, expected_abi=ABI, require_notices=True, source_commit=args.source_commit)
            badging = adb_free_command([args.aapt2, "dump", "badging", args.apk], "aapt2 badging")
            permissions = adb_free_command([args.aapt2, "dump", "permissions", args.apk], "aapt2 permissions")
            proof["permission_names"] = verify_badging(badging, permissions, expected)
            proof["certificate_sha256"] = verify_signature(adb_free_command(
                [args.apksigner, "verify", "--verbose", "--print-certs", args.apk], "apksigner"))
            require(artifact["packaged_build_info"].get("version") == expected["version"]
                    and artifact["packaged_build_info"].get("engine") == "4.6.3",
                    "Packaged source, version or Godot identity differs")
            require(artifact["sha256"] == digest == file_sha(args.apk), "APK mutated during verification")
            proof.update(binary_checked=True, candidate_apk_sha256=digest, candidate_apk_bytes=artifact["bytes"])
        proof["passed"] = True
    except (OSError, ValueError, KeyError, BadZipFile, configparser.Error, subprocess.SubprocessError) as error:
        proof["failure"] = str(error) if isinstance(error, ValueError) else type(error).__name__
    result = json.dumps(proof, indent=2) + "\n"
    if args.report:
        # Fail instead of silently replacing a previous positive or failed receipt.
        with args.report.open("x", encoding="utf-8") as stream:
            stream.write(result)
    sys.stdout.write(result)
    return 0 if proof["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
