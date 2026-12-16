#!/usr/bin/env python3
"""Validate one accepted OROM source/run, then optionally assemble a new delivery.

Inputs are read only. --check-only writes no bundle or reports. The optional
source archive stays separate from the generated evidence ZIP, which contains
no copied repository code/documentation. Historical 0.4 proof is segregated.
"""
from __future__ import annotations

import argparse
import configparser
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import types
from zipfile import ZipFile, ZIP_DEFLATED

ARTIFACTS = ("orom-android-arm64", "orom-build-evidence", "orom-android-evidence", "orom-native-product-evidence", "orom-offline-soak")
BASELINE_COMMIT = "200f89d7a3a46e84c674d93ce3d2e8aedd45a401"
PROFILE_ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
PROFILE_ENGINE_BUILD = "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3"
APKSIG_SHA256 = "c070ed1394629d74641aa0906f60b2ffa1ee77e6366a1f93437f59717b1aeb89"
RUNTIME_ERRORS = re.compile(r"SCRIPT ERROR|Parse Error|Shader compilation failed|FATAL EXCEPTION|Fatal signal|ANR in com\.orom\.stillwaters|\bERROR:|ObjectDB instances leaked|resources still in use|\b[EF]\s+godot\s*:", re.I)
EVIDENCE_SUFFIXES = {".json", ".jsonl", ".log", ".txt", ".csv", ".png", ".jpg", ".jpeg", ".webp", ".wav", ".ogg", ".avi", ".mp4", ".xml"}
# This is a release floor, not an option to reuse a pre-fix APK. In addition,
# every positive native/render gate declared by the selected workflow is read
# from its own raw log. Counts may grow without making this contract stale.
REQUIRED_GATES = (
    ("qa/movement_test.gd", "movement.log", "movement.json", "OROM_MOVEMENT_OK"),
    ("qa/interaction_test.gd", "interaction.log", "interaction.json", "OROM_INTERACTION_OK"),
    ("qa/phone_test.gd", "phone.log", "phone.json", "OROM_PHONE_OK"),
    ("qa/phone_memory_lifecycle_test.gd", "phone-memory-lifecycle.log", "phone-memory-lifecycle.json", "OROM_PHONE_MEMORY_LIFECYCLE_OK"),
    ("qa/phone_lifecycle_test.gd", "phone-lifecycle-native.log", "phone-lifecycle-native.json", "OROM_PHONE_LIFECYCLE_OK"),
    ("qa/phone_lifecycle_capture.gd", "phone-lifecycle-render.log", "phone-lifecycle-render.json", "OROM_PHONE_LIFECYCLE_RENDER_OK"),
    ("qa/product_test.gd", "product.log", "product.json", "OROM_PRODUCT_OK"),
    ("qa/held_pose_test.gd", "held-pose.log", "held-pose.json", "OROM_HELD_POSE_OK"),
    ("qa/phone_hand_test.gd", "phone-hand.log", "phone-hand.json", "OROM_PHONE_HAND_OK"),
    ("qa/phone_idle_test.gd", "phone-idle.log", "phone-idle.json", "OROM_PHONE_IDLE_OK"),
    ("qa/phone_close_capture.gd", "phone-close-render.log", "phone-close-after.json", "OROM_PHONE_CLOSE_CAPTURE_OK"),
    ("qa/orchard_lod_test.gd", "orchard-lod.log", "orchard-lod.json", "OROM_ORCHARD_LOD_OK"),
    ("qa/render_work_capture.gd", "render-work.log", "render-work.json", "OROM_RENDER_WORK_OK"),
    ("qa/performance_meter_test.gd", "performance-meter.log", "performance-meter.json", "OROM_PERFORMANCE_METER_OK"),
    ("qa/performance_settings_test.gd", "performance-settings.log", "performance-settings.json", "OROM_PERFORMANCE_SETTINGS_OK"),
    ("qa/performance_capture.gd", "performance-render.log", "performance-render.json", "OROM_PERFORMANCE_RENDER_OK"),
    ("qa/swimming_test.gd", "swimming-native.log", "swimming-native.json", "OROM_SWIMMING_OK"),
    ("qa/swim_objects_test.gd", "swim-objects.log", "swim-objects.json", "OROM_SWIM_OBJECTS_OK"),
    ("qa/npc_swimming_test.gd", "npc-swimming.log", "npc-swimming.json", "OROM_NPC_SWIMMING_OK"),
    ("qa/swimming_capture.gd", "swimming-render.log", "swim-verified-render.json", "OROM_SWIMMING_RENDER_OK"),
    ("qa/grip_capture.gd", "grip-render.log", "grip-after-render.json", "OROM_GRIP_CAPTURE_OK"),
    ("qa/phone_audio_test.gd", "phone-audio.log", "phone-audio.json", "OROM_PHONE_AUDIO_OK"),
    ("qa/audio_context_test.gd", "audio-context.log", "audio-context.json", "OROM_AUDIO_CONTEXT_OK"),
    ("qa/audio_focus_test.gd", "audio-focus.log", "audio-focus-candidate.json", "OROM_AUDIO_FOCUS_OK"),
    ("qa/vehicle_audio_focus_test.gd", "vehicle-audio-focus.log", "vehicle-audio-focus-candidate.json", "OROM_VEHICLE_AUDIO_FOCUS_OK"),
    ("qa/cabin_quality_test.gd", "cabin-quality.log", "cabin-quality.json", "OROM_CABIN_QUALITY_OK"),
    ("qa/cabin_quality_capture.gd", "cabin-quality-render.log", "cabin-quality-render.json", "OROM_CABIN_RENDER_OK"),
    ("qa/mobile_quality_profile_capsule_test.gd", "mobile-quality-capsule.log", "mobile-quality-capsule.json", "OROM_MOBILE_QUALITY_CAPSULE_OK"),
    ("qa/steering_quality_contacts.gd", "steering-quality-contacts.log", "steering-quality-contacts.json", "OROM_STEERING_QUALITY_CONTACTS_OK"),
    ("qa/steering_grip_quality_test.gd", "steering-grip-quality.log", "steering-grip-quality.json", "OROM_STEERING_GRIP_QUALITY_OK"),
    ("qa/fauna_quality_motion_test.gd", "fauna-quality-motion.log", "fauna-quality-motion.json", "OROM_FAUNA_QUALITY_MOTION_OK"),
    ("qa/fauna_quality_flee_test.gd", "fauna-quality-flee.log", "fauna-quality-flee.json", "OROM_FAUNA_QUALITY_FLEE_OK"),
    ("qa/fauna_quality_turn_test.gd", "fauna-quality-turn.log", "fauna-quality-turn.json", "OROM_FAUNA_QUALITY_TURN_OK"),
    ("qa/fauna_quality_recovery_test.gd", "fauna-quality-recovery.log", "fauna-quality-recovery.json", "OROM_FAUNA_QUALITY_RECOVERY_OK"),
    ("qa/fauna_quality_behavior_test.gd", "fauna-quality-behavior.log", "fauna-quality-behavior.json", "OROM_FAUNA_QUALITY_BEHAVIOR_OK"),
    ("qa/fauna_quality_lifecycle_test.gd", "fauna-quality-lifecycle.log", "fauna-quality-lifecycle.json", "OROM_FAUNA_QUALITY_LIFECYCLE_OK"),
    ("qa/fauna_quality_audio_test.gd", "fauna-quality-audio.log", "fauna-quality-audio/results.json", "OROM_FAUNA_QUALITY_AUDIO_OK"),
    ("qa/fauna_quality_capture.gd", "fauna-quality-capture.log", "fauna-quality-after-all-combined.json", "OROM_FAUNA_QUALITY_CAPTURE_OK"),
    ("qa/fauna_quality_profile.gd", "fauna-quality-profile.log", "fauna-quality-profile-after-combined.json", "OROM_FAUNA_QUALITY_PROFILE_OK"),
    ("qa/terrain_quality_walk_test.gd", "terrain-quality-walk.log", "terrain-quality-walk.json", "OROM_TERRAIN_QUALITY_WALK_OK"),
    ("qa/coast_surface_capture.gd", "coast-surface-render.log", "coast-surface-render.json", "OROM_COAST_SURFACE_RENDER_OK"),
    ("qa/coast_haze_test.gd", "coast-haze-native.log", "coast-haze-native.json", "OROM_COAST_HAZE_OK"),
    ("qa/coast_boundary_test.gd", "coast-boundary-native.log", "coast-boundary-native.json", "OROM_COAST_BOUNDARY_OK"),
    ("qa/coast_boundary_equivalence_test.gd", "coast-boundary-equivalence.log", "coast-boundary-equivalence.json", "OROM_COAST_BOUNDARY_EQUIVALENCE_OK"),
    ("qa/coast_boundary_profile.gd", "coast-boundary-worker-profile.log", "coast-boundary-worker-profile.json", "OROM_COAST_BOUNDARY_PROFILE_OK"),
    ("qa/coast_haze_capture.gd", "coast-haze-render.log", "coast-haze-render.json", "OROM_COAST_HAZE_RENDER_OK"),
    ("qa/night_sky_quality_capture.gd", "night-sky-quality-render.log", "night-sky-quality-render.json", "OROM_NIGHT_SKY_QUALITY_RENDER_OK"),
    ("qa/night_sky_quality_deband_capture.gd", "night-sky-deband-render.log", "night-sky-deband-render.json", "OROM_NIGHT_SKY_DEBAND_RENDER_OK"),
    ("qa/player_startup_test.gd", "player-startup-native.log", "player-startup-native.json", "OROM_PLAYER_STARTUP_OK"),
    ("qa/player_startup_test.gd", "player-startup-render.log", "player-startup-render.json", "OROM_PLAYER_STARTUP_OK"),
    ("qa/npc_obstacles_test.gd", "npc-obstacles.log", "npc-obstacles.json", "OROM_NPC_OBSTACLES_OK"),
    ("qa/npc_obstacles_capture.gd", "npc-obstacles-capture.log", "npc-obstacles-capture.json", "OROM_NPC_OBSTACLES_CAPTURE_OK"),
)
WRAPPED_GATES = {
    "qa/performance_settings_test.gd": "tools/test_performance_settings.py",
    "qa/performance_capture.gd": "tools/test_performance_capture.py",
    "qa/fauna_quality_capture.gd": "tools/fauna_quality_render.py",
    "qa/fauna_quality_profile.gd": "tools/fauna_quality_render.py",
}
JAVA_VERIFY = r'''import com.android.apksig.ApkVerifier;
import java.io.File;
import java.security.MessageDigest;
import java.util.HexFormat;
public class DeliveryVerifyApk {
 public static void main(String[] args) throws Exception {
  ApkVerifier.Result r = new ApkVerifier.Builder(new File(args[0])).build().verify();
  System.out.print("{\"verified\":"+r.isVerified()+",\"v1\":"+r.isVerifiedUsingV1Scheme()+",\"v2\":"+r.isVerifiedUsingV2Scheme()+",\"v3\":"+r.isVerifiedUsingV3Scheme()+",\"signers\":[");
  for(int i=0;i<r.getSignerCertificates().size();i++) {
   if(i>0)System.out.print(",");
   var c=r.getSignerCertificates().get(i);
   System.out.print("{\"sha256\":\""+HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(c.getEncoded()))+"\",\"public_key_algorithm\":\""+c.getPublicKey().getAlgorithm()+"\"}");
  }
  System.out.println("],\"error_count\":"+r.getErrors().size()+",\"warning_count\":"+r.getWarnings().size()+"}");
  for(var e:r.getErrors())System.err.println(e);
  if(!r.isVerified())System.exit(1);
 }
}'''


class Refusal(RuntimeError):
    pass


def require(condition, message):
    if not condition:
        raise Refusal(message)


def finite_positive(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) and value > 0


def digest(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read_json(path: Path):
    require(path.is_file() and not path.is_symlink(), f"Missing/unsafe JSON: {path}")
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path: Path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def one(root: Path, filename: str) -> Path:
    found = sorted(path for path in root.rglob(filename) if path.is_file())
    require(len(found) == 1, f"Expected one {filename} under {root}, found {found}")
    require(not found[0].is_symlink(), f"Symlink input: {found[0]}")
    return found[0]


def run(command: list[str], timeout=120) -> bytes:
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
    require(result.returncode == 0, f"Command failed ({result.returncode}): {command[0]}\n{result.stderr.decode(errors='replace')[-4000:]}")
    return result.stdout


def git(repo: Path, *args: str) -> bytes:
    return run(["git", "-C", str(repo), *args])


def source_module(repo: Path, commit: str, path: str):
    data = git(repo, "show", f"{commit}:{path}")
    module = types.ModuleType("orom_delivery_" + Path(path).stem)
    module.__file__ = f"git:{commit}:{path}"
    exec(compile(data, module.__file__, "exec"), module.__dict__)
    return module


def source_tree(repo: Path, commit: str) -> dict[str, str]:
    result = {}
    for entry in git(repo, "ls-tree", "-rz", "--full-tree", commit).split(b"\0"):
        if entry:
            metadata, name = entry.split(b"\t", 1)
            mode, kind, blob = metadata.decode().split()
            require(kind == "blob" and mode != "120000", "Source archive contains a link/submodule")
            result[name.decode()] = blob
    return result


def verify_source_hashes(repo, commit, recorded, label, *, allow_prepared_assets=False):
    """Compare recorded SHA-256s to exact Git blob bytes, not dirty worktree."""
    require(isinstance(recorded, dict) and recorded, f"Missing source hashes: {label}")
    tree = source_tree(repo, commit)
    checked, prepared = {}, {}
    for name, value in recorded.items():
        relative = str(archive_name(name.removeprefix("res://")))
        sha = value.get("sha256") if isinstance(value, dict) else value
        require(isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{64}", sha), f"Invalid source hash: {label}/{relative}")
        if relative not in tree:
            require(allow_prepared_assets and relative.startswith("assets/"), f"Uncommitted source in report: {label}/{relative}")
            prepared[relative] = sha
            continue
        data = git(repo, "cat-file", "blob", tree[relative])
        require(hashlib.sha256(data).hexdigest() == sha, f"Stale source hash: {label}/{relative}")
        if isinstance(value, dict):
            for key in ("git_blob", "blob"):
                if key in value:
                    require(value[key] == tree[relative], f"Wrong source Git blob: {label}/{relative}")
            if "bytes" in value:
                require(type(value["bytes"]) is int and value["bytes"] == len(data), f"Wrong source byte count: {label}/{relative}")
        checked[relative] = sha
    return {"verified_git_files": checked, "prepared_asset_hashes_recorded_by_CI": prepared,
            "prepared_asset_scope": "Untracked prepared assets are recorded by this exact artifact/run; they are not described as Git blobs."}


def archive_name(name: str) -> PurePosixPath:
    clean = name[:-1] if name.endswith("/") else name
    require(clean and "\\" not in clean and "\x00" not in clean and not clean.startswith("/")
            and all(part not in ("", ".", "..") for part in clean.split("/"))
            and not re.match(r"^[A-Za-z]:", clean), f"Unsafe ZIP path: {name!r}")
    return PurePosixPath(clean)


def secret_path(name: str) -> bool:
    path = PurePosixPath(name.lower())
    return any(part in (".git", ".ci-test-signing", ".ssh", ".env") for part in path.parts) or path.suffix in (".keystore", ".jks", ".p12", ".pfx", ".key")


def evidence_file_allowed(name: str) -> bool:
    """Only generated proof/media; Git-backed code/docs and archives stay out."""
    path = PurePosixPath(name)
    if secret_path(name):
        return False
    if path.name in ("SOURCE_COMMIT", "SHA256SUMS", "OROM-world-v2.save", "OROM-world-v2.save.bak"):
        return True
    if path.name.upper().startswith(("LICENSE", "THIRD_PARTY_NOTICES", "README")):
        return False
    return path.suffix.lower() in EVIDENCE_SUFFIXES


def inspect_archive(archive: Path, extracted: Path | None = None) -> dict:
    require(archive.is_file() and not archive.is_symlink(), f"Missing artifact ZIP: {archive}")
    members = {}
    with ZipFile(archive) as bundle:
        require(bundle.testzip() is None, f"ZIP CRC failure: {archive}")
        names = set()
        for item in bundle.infolist():
            relative = archive_name(item.filename)
            require(str(relative) not in names, f"Duplicate ZIP member: {item.filename}")
            names.add(str(relative))
            require(not stat.S_ISLNK(item.external_attr >> 16), f"Symlink ZIP member: {item.filename}")
            require(not secret_path(item.filename), f"Private signing material: {item.filename}")
            if item.is_dir():
                continue
            with bundle.open(item) as stream:
                sha = hashlib.file_digest(stream, "sha256").hexdigest()
            members[str(relative)] = {"bytes": item.file_size, "sha256": sha}
            if extracted is not None:
                actual = extracted.joinpath(*relative.parts)
                require(actual.resolve().is_relative_to(extracted.resolve()) and actual.is_file() and not actual.is_symlink(), f"Missing/unsafe extracted member: {actual}")
                require(actual.stat().st_size == item.file_size and digest(actual) == sha, f"Extracted artifact differs from ZIP: {actual}")
        if extracted is not None:
            actual_names = {str(p.relative_to(extracted)) for p in extracted.rglob("*") if p.is_file()}
            require(actual_names == set(members), f"Unexpected extracted files: {sorted(actual_names ^ set(members))[:8]}")
    return {"file": archive.name, "bytes": archive.stat().st_size, "sha256": digest(archive), "members": members}


def artifact_identity(receipt: dict, name: str, commit: str, run_id: int, index: dict | None):
    require(receipt.get("name") == name and receipt.get("crc_verified") is True, f"Unverified/wrong receipt: {name}")
    if "source_commit" in receipt:
        require(receipt["source_commit"] == commit, f"Stale artifact source: {name}")
    workflow = receipt.get("workflow_run")
    if not isinstance(workflow, dict):
        require(isinstance(index, dict), f"Receipt {name} lacks run identity; provide --artifact-index")
        rows = [r for r in index.get("artifacts", []) if r.get("id") == receipt.get("id") and r.get("name") == name]
        require(len(rows) == 1, f"Artifact index cannot bind receipt: {name}")
        workflow = rows[0].get("workflow_run", index.get("workflow_run"))
        require(rows[0].get("digest") == receipt.get("digest"), f"Artifact-index digest differs: {name}")
    require(isinstance(workflow, dict) and workflow.get("id") == run_id and workflow.get("head_sha") == commit, f"Artifact belongs to another run/source: {name}")


def verify_signature(apk, jar, jar_sha, expected_cert, ci_signature):
    require(digest(jar) == jar_sha, "apksig JAR hash differs from explicit verifier pin")
    with tempfile.TemporaryDirectory(prefix="orom-apksig-") as directory:
        java = Path(directory) / "DeliveryVerifyApk.java"
        java.write_text(JAVA_VERIFY, encoding="utf-8")
        proof = json.loads(run(["java", "--class-path", str(jar), str(java), str(apk)], 180))
    require(proof.get("verified") is True and proof.get("error_count") == 0 and (proof.get("v2") is True or proof.get("v3") is True), "Independent cryptographic signature validation failed")
    certificates = [r.get("sha256") for r in proof.get("signers", [])]
    require(certificates == [expected_cert], f"Unexpected APK signer: {certificates}")
    actual_ci = re.findall(r"certificate SHA-256 digest:\s*([0-9a-f]{64})", ci_signature.read_text())
    require(actual_ci == certificates, "Independent signer differs from CI apksigner output")
    proof.update({"verifier": "Independent local com.android.apksig 8.6.1", "verifier_jar_sha256": jar_sha, "apk_sha256": digest(apk), "expected_previous_development_certificate": expected_cert})
    return proof


def check_report(report, label):
    require(isinstance(report, dict), f"Report is not an object: {label}")
    if "passed" in report:
        require(report["passed"] is True, f"Failed report: {label}")
    if "failures" in report:
        require(report["failures"] == [], f"Nonempty failures: {label}")
    for flag in ("completed", "source_stable", "source_unchanged"):
        if flag in report:
            require(report[flag] is True, f"Incomplete/unstable report: {label}")
    checks = report.get("checks")
    if isinstance(checks, list):
        require(checks and all(isinstance(c, dict) and c.get("passed") is True for c in checks), f"Failed/empty checks: {label}")
        return len(checks)
    if isinstance(checks, dict):
        require(checks and all(value is True for value in checks.values()), f"Failed/empty check mapping: {label}")
        return len(checks)
    if isinstance(checks, int) and not isinstance(checks, bool):
        require(checks > 0 and report.get("failures") == [], f"Unverified numeric check count: {label}")
        return checks
    raise Refusal(f"No verifiable checks: {label}")


def workflow_gates(text):
    """Read the existing shell gate forms; never execute workflow commands."""
    gates = {}
    wrapped = re.compile(r"^\s*run_(?:fixed_)?gate\s+res://([\w./-]+)\s+(OROM_[A-Z0-9_]+_OK)\s+build/([\w./-]+\.log)(?:\s+\d+)?\s*$")
    asserted = re.compile(r"^\s*grep\s+-F\s+(['\"]?)(OROM_[A-Z0-9_]+_OK)\1\s+build/([\w./-]+\.log)\s*$")
    for line in text.splitlines():
        row = wrapped.fullmatch(line)
        if row:
            script, marker, log = row.groups()
        else:
            row = asserted.fullmatch(line)
            if not row:
                continue
            _, marker, log = row.groups(); script = None
        key = (log, marker)
        gates[key] = {"log": log, "marker": marker, "script": script or gates.get(key, {}).get("script")}
    require(gates, "Exact-source workflow declares no recognized required gates")
    return list(gates.values())


def require_gate_marker(path, marker):
    lines = [re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", line).strip()
             for line in path.read_text(errors="replace").splitlines()]
    success = re.compile(r"^" + re.escape(marker) + r"(?:$|[\s:{])")
    require(any(success.search(line) for line in lines), f"Missing actual gate result {marker}: {path}")
    require(not any(re.match(r"^(?:FAIL\b|OROM_[A-Z0-9_]+_FAILED\b)", line) for line in lines), f"Failed assertion retained in gate log: {path}")
    return {"file": path.name, "marker": marker, "sha256": digest(path), "bytes": path.stat().st_size}


def media_references(value):
    """Only explicitly saved native media; user:// paths have separate checks."""
    if isinstance(value, dict):
        path = value.get("path")
        if isinstance(path, str) and path.startswith("res://build/"):
            name = str(archive_name(path.removeprefix("res://")))
            if PurePosixPath(name).suffix.lower() in {".png", ".jpg", ".jpeg", ".wav", ".avi", ".mp4"}:
                yield value
        for name in value.get("files", []) if isinstance(value.get("files"), list) else []:
            if isinstance(name, str) and name.startswith("res://build/"):
                yield from media_references({"path": name})
        for child in value.values():
            yield from media_references(child)
    elif isinstance(value, list):
        for child in value:
            yield from media_references(child)


def inspect_report_media(root, report, label):
    found = {}
    for row in media_references(report):
        name = PurePosixPath(row["path"]).name
        path = one(root, name)
        require(row.get("saved", True) is True, f"Unsaved capture in {label}: {name}")
        actual = {"sha256": digest(path), "bytes": path.stat().st_size}
        if "sha256" in row:
            require(row["sha256"] == actual["sha256"], f"Captured media hash mismatch: {label}/{name}")
        if "bytes" in row:
            require(row["bytes"] == actual["bytes"], f"Captured media length mismatch: {label}/{name}")
        if path.suffix == ".wav":
            import wave
            import numpy as np
            with wave.open(str(path), "rb") as wav:
                require(wav.getsampwidth() == 2 and wav.getnchannels() in (1, 2), f"Unexpected mixer PCM format: {name}")
                frames, channels, rate = wav.getnframes(), wav.getnchannels(), wav.getframerate()
                pcm = np.frombuffer(wav.readframes(frames), dtype="<i2").astype(np.float64) / 32768.0
            require(pcm.size == frames * channels and frames > 0, f"Missing mixer PCM: {name}")
            rms = float(np.sqrt(np.mean(pcm * pcm))); peak = float(np.max(np.abs(pcm)))
            # Capture stores float PCM then quantizes to16 bits in one fixture.
            # A one-LSB tolerance permits that documented conversion, not a
            # fabricated silent substitute for a non-silent capture.
            for metric, computed in (("rms", rms), ("peak", peak)):
                if metric in row:
                    require(abs(float(row[metric]) - computed) <= 1.1 / 32767.0, f"Reported {metric} differs from actual WAV: {name}")
            if "samples" in row:
                require(row["samples"] == pcm.size, f"Mixer sample count differs: {name}")
            if "frames" in row:
                require(row["frames"] == frames, f"Mixer frame count differs: {name}")
            actual.update({"frames": frames, "channels": channels, "sample_rate": rate, "decoded_rms": rms, "decoded_peak": peak})
        elif path.suffix.lower() in {".png", ".jpg", ".jpeg"}:
            from PIL import Image
            with Image.open(path) as image:
                image.verify()
                actual["dimensions"] = list(image.size)
        found[name] = actual
    return found


def verify_declared_gate_sources(repo, commit, script, recorded, label, *, constant="SOURCES", allow_prepared_assets=False):
    text = git(repo, "show", f"{commit}:{script}").decode()
    declared = re.search(r"(?m)^\s*const\s+" + re.escape(constant) + r"\s*(?::=|=)\s*(\[[^\]]*\])", text)
    require(declared is not None, f"Gate has no declared source inventory: {label}")
    inventory = json.loads(declared[1])
    require(isinstance(inventory, list) and inventory and all(isinstance(path, str) for path in inventory), f"Invalid source inventory: {label}")
    require(isinstance(recorded, dict) and set(recorded) == set(inventory), f"Report omits or changes its declared source inventory: {label}")
    return verify_source_hashes(repo, commit, recorded, label, allow_prepared_assets=allow_prepared_assets)


def verify_steering_grip_sources(repo, commit, report):
    """Keep the palm oracle's declared inputs; only its four prepared skins may be untracked."""
    require(report.get("phase") == "after" and report.get("source_unchanged") is True,
            "Steering grip gate is not the unchanged after phase")
    proof = verify_declared_gate_sources(repo, commit, "qa/steering_grip_quality_test.gd",
        report.get("source_hashes"), "steering-grip-quality.json", allow_prepared_assets=True)
    prepared_skins = {f"assets/characters/{name}.glb" for name in ("player", "player_arms", "visitor", "firuz")}
    require(set(proof["prepared_asset_hashes_recorded_by_CI"]) <= prepared_skins,
            "Steering grip gate treats a non-character input as an untracked prepared skin")
    return proof


def verify_apk_version_code(repo, commit, actual):
    """Compare real aapt badging with the Android preset in the exact selected Git commit."""
    raw = git(repo, "show", f"{commit}:export_presets.cfg")
    config = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=True)
    config.optionxform = str
    try:
        config.read_string(raw.decode())
    except (configparser.Error, UnicodeError) as error:
        raise Refusal("Invalid selected export preset syntax") from error
    require(not config.defaults(), "Godot export presets cannot inherit INI defaults")
    matches = [section for section in config.sections()
               if re.fullmatch(r"preset\.[0-9]+", section)
               and config[section].get("name", "").strip() == '"Android"']
    require(len(matches) == 1 and config[matches[0]].get("platform", "").strip() == '"Android"',
            "Selected source has no unique Android export preset")
    section = matches[0] + ".options"
    expected = config[section].get("version/code", "").strip() if section in config else ""
    require(re.fullmatch(r"[1-9][0-9]{0,9}", expected) is not None
            and 0 < int(expected) < (1 << 31), "Selected Android version/code is not a positive int32")
    require(type(actual) is str and re.fullmatch(r"[1-9][0-9]{0,9}", actual) is not None
            and 0 < int(actual) < (1 << 31), "APK versionCode is not a positive int32")
    require(int(actual) == int(expected), "APK versionCode differs from the exact selected Android export preset")
    return {"preset": "Android", "preset_section": matches[0],
            "expected_version_code": int(expected), "apk_version_code": int(actual),
            "export_presets_sha256": hashlib.sha256(raw).hexdigest()}


def inspect_boundary_worker_profile(report):
    """Validate measured CPU work without inventing a performance threshold."""
    require(report.get("engine_sha256") == PROFILE_ENGINE_SHA256 and report.get("engine_unchanged") is True,
            "Coast worker profile lacks the unchanged official engine")
    require(report.get("display") == "headless" and report.get("timing_threshold_applied") is False
            and report.get("errors") == [], "Coast worker profile is not clean threshold-free CPU evidence")
    samples = report.get("samples", [])
    order = [(name, index) for index, names in enumerate((
        ("baseline", "unoptimized", "optimized"), ("optimized", "baseline", "unoptimized"),
        ("unoptimized", "optimized", "baseline"), ("baseline", "optimized", "unoptimized"))) for name in names]
    require(isinstance(samples, list) and all(isinstance(row, dict) and type(row.get("round")) is int for row in samples)
            and [(row.get("variant"), row.get("round")) for row in samples] == order,
            "Coast worker profile omits or reorders its twelve real jobs")
    for row in samples:
        require(row.get("worker_main") is False and finite_positive(row.get("worker_ms"))
                and row.get("horizon_nodes") == 1, "Coast worker job lacks actual off-thread work or native finalization")
        stages = row.get("main_stage_ms", [])
        require(isinstance(stages, list) and len(stages) == 3
                and all(isinstance(ms, (int, float)) and not isinstance(ms, bool) and math.isfinite(ms) and ms >= 0 for ms in stages),
                "Coast worker job lacks all three measured native finalization stages")
        require(all(type(row.get(key)) is int and row[key] > 0 for key in ("vertices", "triangles", "array_bytes")),
                "Coast worker job has no actual mesh output")
    for name in ("baseline", "unoptimized", "optimized"):
        rows = [row for row in samples if row["variant"] == name and row["round"] > 0]
        times = sorted(row["worker_ms"] for row in rows)
        stages = sorted(row["main_stage_ms"][0] for row in rows)
        expected = {"samples": len(rows), "worker_median_ms": times[len(times) // 2], "worker_min_ms": times[0],
                    "worker_max_ms": times[-1], "mesh_finalize_median_ms": stages[len(stages) // 2], "mesh_finalize_max_ms": stages[-1]}
        require(report.get(name) == expected, f"Coast worker {name} summary differs from its measured rows")
    return {"jobs": len(samples), "engine_sha256": report["engine_sha256"], "timing_threshold_applied": False,
            "scope": "Headless CPU worker and native mesh finalization only; no renderer, Android or FPS inference."}


def inspect_player_startup(report, rendered):
    require(report.get("phase") == "after" and report.get("rendered") is rendered
            and report.get("first_frame_defect_observed") is False, "Before/incorrect-mode startup evidence cannot prove the fix")
    observations = report.get("observations", [])
    require(isinstance(observations, list) and all(isinstance(row, dict) for row in observations), "Invalid startup observations")
    first = [row for row in observations if row.get("event") == "first_completed_frame"]
    created = [row for row in observations if row.get("event") == "main_ready_before_first_draw"]
    require(len(first) == 1 and len(created) == 1, "Startup observation omits the actual first frame")
    for row in (created[0], first[0]):
        modes = row.get("body_shadow_modes", [])
        require(row.get("first_person_intent") is False and row.get("first_person_arms") is False
                and row.get("arms_visible") is False and row.get("camera_is_current") is True
                and finite_positive(row.get("camera_distance")) and row["camera_distance"] > .75
                and isinstance(modes, list) and modes and all(mode == 1 for mode in modes),
                "Startup first frame still exposes close-camera proxies or hides the body")
    require(created[0].get("draw_events") == 0 and created[0].get("physics_events") == 0,
            "Startup state was staged after simulation/rendering")
    if rendered:
        require(report.get("renderer") == "mobile" and first[0].get("draw_events") == 1,
                "Startup capture skipped the first actual Mobile frame")
        expected = {"res://build/player-startup-after-" + label + ".png" for label in ("first-frame", "settled", "first-person", "returned")}
        require({row.get("path") for row in report.get("views", [])} == expected, "Startup capture omits a camera transition view")
    return {"first_frame_camera_distance": first[0]["camera_distance"], "rendered": rendered,
            "scope": "Actual first cold scene frame and native camera transitions; no warmup frames omitted."}


def inspect_render_work_measurements(report):
    """Retain real ABBA observations, without treating a timing target as fact."""
    rows = report.get("measurements")
    expected = [(stage, kind, index, index in (1, 2))
                for stage, kind in (("coast-day", "water"), ("orchard-profile", "orchard")) for index in range(4)]
    require(isinstance(rows, list) and all(isinstance(row, dict) for row in rows)
            and [(row.get("stage"), row.get("kind"), row.get("pass_index"), row.get("candidate")) for row in rows] == expected,
            "Render work omits/reorders actual ABBA passes")
    for row in rows:
        require(row.get("simulation_frozen") is True and row.get("inspection") is True
                and row.get("sample_frames") == 60 and finite_positive(row.get("render_scale"))
                and math.isclose(row["render_scale"], .85, abs_tol=1e-6),
                "Render work scope or sampling settings differ")
        intervals = row.get("raw_frame_intervals_ms", [])
        calls = row.get("raw_draw_calls", [])
        primitives = row.get("raw_primitives", [])
        require(all(isinstance(values, list) and len(values) == 60 and all(finite_positive(value) for value in values)
                    for values in (intervals, calls, primitives)), "Render work is missing raw interval/submission samples")
        elapsed = row.get("elapsed_seconds")
        require(finite_positive(elapsed) and 0 <= elapsed - sum(intervals) / 1000 < .05,
                "Render work wall duration differs from actual intervals")
        metrics = {"mean_fps": 60 / elapsed, "frame_p50_ms": sorted(intervals)[30],
                   "frame_p95_ms": sorted(intervals)[57], "median_draw_calls": sorted(calls)[30],
                   "median_primitives": sorted(primitives)[30]}
        require(all(finite_positive(row.get(key)) and math.isclose(row[key], value, rel_tol=1e-5, abs_tol=.001)
                    for key, value in metrics.items()), "Render work summaries differ from raw measurements")
        stream = row.get("stream", {})
        require(stream.get("backdrop_ready") is True and stream.get("worker_active") is False
                and stream.get("finalizing") is False and stream.get("queued_cells") == 0
                and stream.get("queued_unloads") == 0, "Render timing still includes unfinished terrain streaming")
    loading = report.get("loading", [])
    require(isinstance(loading, list) and [row.get("stage") for row in loading] == ["coast", "orchard"]
            and all(finite_positive(row.get("wall_ms")) for row in loading), "Render work omits separate streaming observations")
    return {"passes": len(rows), "samples_per_pass": 60, "timing_threshold_applied": False,
            "scope": "Same-scene frozen-simulation rendering ABBA; excludes autosave and ambient/vehicle audio. No Android FPS inference."}


def inspect_render_settling(root, report):
    from PIL import Image, ImageChops
    observations_verified = 0
    for pair in report.get("image_pairs", []):
        decoded = []
        for side in ("before", "after"):
            row = pair.get(side, {}); settled = row.get("settling", {})
            frames = settled.get("observations", [])
            require(settled.get("ready") is True and settled.get("minimum_draws") == 24
                    and settled.get("required_stable_observations") == 12 and settled.get("maximum_draws") == 60
                    and settled.get("maximum_wall_ms") == 90000
                    and isinstance(frames, list) and 24 <= len(frames) <= 60
                    and settled.get("actual_draws") == len(frames), "A/B capture lacks bounded actual lighting convergence")
            previous = None; streak = 0; last_time = -1
            for index, frame in enumerate(frames, 1):
                sha = frame.get("sha256_pixels"); tick = frame.get("elapsed_wall_ms")
                require(frame.get("actual_draw") == index and isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{64}", sha)
                        and finite_positive(tick) and last_time <= tick <= 90000,
                        "A/B readiness observations are missing, reordered or outside bounds")
                identical = previous is not None and sha == previous
                streak = streak + 1 if identical else 0
                require(frame.get("unchanged_from_previous") is identical and frame.get("stable_streak") == streak,
                        "A/B readiness reports stability that its actual pixel hashes do not support")
                previous = sha; last_time = tick
            require(streak >= 12 and settled.get("stable_consecutive_observations") == streak
                    and last_time <= settled.get("elapsed_wall_ms", -1) <= 90000
                    and row.get("pixel_sha256") == previous, "A/B saved image was captured before observed convergence")
            channels = row.get("image_channels"); mode = {3: "RGB", 4: "RGBA"}.get(channels)
            require(mode is not None and row.get("image_format") == mode + "8", "A/B pixel layout is unsupported")
            path = one(root, Path(row.get("path", "")).name)
            with Image.open(path) as original:
                image = original.convert(mode)
                require(list(image.size) == row.get("image_size")
                        and hashlib.sha256(image.tobytes()).hexdigest() == previous,
                        "Actual saved PNG bytes differ from converged pixel observations")
                decoded.append(image.copy())
            observations_verified += len(frames)
        if pair.get("stage", "").startswith("water-") or pair.get("stage") == "orchard-near":
            require(decoded[0].mode == decoded[1].mode and decoded[0].size == decoded[1].size, "Matched A/B image formats differ")
            maximum = max(high for _, high in ImageChops.difference(*decoded).getextrema())
            require(maximum <= 1 and pair.get("difference", {}).get("maximum_channel_delta") == maximum,
                    "Actual matched image pixels exceed the retained visual equality criterion")
    return {"observed_frames": observations_verified, "minimum_draws": 24, "required_stable_intervals": 12,
            "scope": "Actual same-variant convergence before each capture; production sky mode and the one-LSB comparison remain unchanged."}


def inspect_night_media(root, report, deband):
    """Recheck actual night PNGs, convergence and raw timing, not art quality."""
    from PIL import Image
    import numpy as np
    prefix = "night-sky-deband" if deband else "night-sky-quality"
    stages = {"coast-night", "moon-night", "cloud-night", "day", "water-night"}
    pairs = report.get("image_pairs", [])
    require(report.get("renderer") == "mobile" and report.get("resolution") == [1280, 720]
            and len(pairs) == 5 and {row.get("stage") for row in pairs} == stages,
            "Night comparison lacks its five original Mobile camera scenarios")
    expected = {f"res://build/{prefix}-{stage}-{side}.png"
                for stage in stages for side in ("before", "after")}
    if deband:
        expected |= {f"res://build/{prefix}-motion/frame-{i:02d}.png" for i in range(24)}
        expected |= {f"res://build/{prefix}-motion-{phase}.png" for phase in ("start", "return")}
    require(set(report.get("files", [])) == expected and len(report["files"]) == len(expected),
            "Night comparison omits or duplicates an original image")
    media = inspect_report_media(root, report, prefix)
    require(len(media) == len(expected) and all(row.get("dimensions") == [1280, 720] for row in media.values()),
            "Night comparison media is incomplete or has different dimensions")
    observed = 0
    for pair in pairs:
        images = []
        for side in ("before", "after"):
            row = pair[side]; settled = row.get("settling", {}); frames = settled.get("observations", [])
            require(row.get("path") == f"res://build/{prefix}-{pair['stage']}-{side}.png"
                    and settled.get("ready") is True and settled.get("minimum_draws") == 24
                    and settled.get("required_stable") == 12 and settled.get("maximum_draws") == 60
                    and settled.get("maximum_wall_ms") == 90000 and 24 <= len(frames) <= 60
                    and settled.get("actual_draws") == len(frames), "Night lighting convergence bounds changed")
            previous = None; streak = 0; last_time = -1
            for index, frame in enumerate(frames, 1):
                sha = frame.get("pixel_sha256"); tick = frame.get("wall_ms")
                require(frame.get("draw") == index and isinstance(sha, str) and re.fullmatch(r"[0-9a-f]{64}", sha)
                        and finite_positive(tick) and last_time <= tick <= 90000,
                        "Night lighting observations are missing, reordered or out of bounds")
                identical = previous is not None and sha == previous
                streak = streak + 1 if identical else 0
                require(frame.get("unchanged") is identical and frame.get("stable_streak") == streak,
                        "Night convergence is contradicted by actual recorded pixel hashes")
                previous = sha; last_time = tick
            require(streak >= 12 and settled.get("stable_consecutive") == streak
                    and last_time <= settled.get("elapsed_wall_ms", -1) <= 90000,
                    "Night image was captured before its original stability requirement")
            with Image.open(one(root, Path(row["path"]).name)) as image:
                require(image.mode in ("RGB", "RGBA") and list(image.size) == row.get("image_size")
                        and hashlib.sha256(image.tobytes()).hexdigest() == previous,
                        "Saved night PNG differs from its converged native pixel bytes")
                images.append(np.asarray(image).astype(np.int16))
            observed += len(frames)
        require(images[0].shape == images[1].shape, "Night A/B formats differ")
        delta = images[1] - images[0]; maximum = int(np.abs(delta).max())
        difference = pair.get("difference", {})
        require(difference.get("valid") is True and difference.get("maximum_channel_delta") == maximum
                and difference.get("changed_channels") == int(np.count_nonzero(delta)),
                "Night A/B reported differences disagree with the original PNGs")
        if pair["stage"] == "day":
            require(maximum <= 1, "Night change modifies original daylight beyond one LSB")
        if pair["stage"] in ("coast-night", "moon-night"):
            require(maximum > 0, "Night candidate has no actual visible star/dither change")
        if deband:
            means = delta[..., :3].mean(axis=(0, 1)); luma = float(means @ np.array([.2126, .7152, .0722]))
            require(maximum <= 9 and float(np.abs(means).max()) <= 1 and abs(luma) <= 1,
                    "Night dither exceeds its original grain/brightness bounds")
            require(np.allclose(difference.get("mean_signed_rgb", []), means, rtol=0, atol=1e-6),
                    "Night dither reported mean differs from actual PNG pixels")
        for key in ("draw_calls", "primitives", "texture_bytes", "buffer_bytes"):
            require(pair["before"].get(key) == pair["after"].get(key), "Night A/B changes geometry/resources")
        if pair["stage"] == "water-night":
            water = pair.get("water", {})
            require(water.get("unobstructed_lake_samples", 0) > 100
                    and 0 <= water.get("maximum_channel_delta", -1) <= 1.01,
                    "Night comparison lost its source-bound actual unobstructed water-ray witness")
    if deband:
        motion = report.get("motion_frames", [])
        require(len(motion) == 24, "Night camera sweep is incomplete")
        elapsed = 0; origin = motion[0].get("camera_origin")
        for index, frame in enumerate(motion):
            interval = frame.get("draw_interval_us")
            require(frame.get("frame") == index and finite_positive(interval)
                    and frame.get("elapsed_us") == elapsed + interval
                    and frame.get("path") == f"res://build/{prefix}-motion/frame-{index:02d}.png"
                    and frame.get("camera_origin") == origin
                    and abs(frame.get("yaw_radians", math.inf)) <= math.radians(1.25001),
                    "Night sweep loses actual order/cadence or fixed-origin bounded motion")
            elapsed += interval
        require(motion[5]["yaw_radians"] > 0 and motion[17]["yaw_radians"] < 0,
                "Night sweep does not preserve both directions")
        with Image.open(one(root, prefix + "-motion-start.png")) as first, Image.open(one(root, prefix + "-motion-return.png")) as last:
            require(first.mode == last.mode and first.tobytes() == last.tobytes(),
                    "Actual returned night camera flickers with time")
        timings = report.get("measurements", [])
        require(len(timings) == 2 and [row.get("phase") for row in timings] == ["before", "after"],
                "Night comparison lacks its two original short rendering samples")
        for row in timings:
            values = row.get("raw_frame_intervals_ms", [])
            require(row.get("sample_frames") == len(values) == 60 and all(finite_positive(v) for v in values)
                    and row.get("inspection") is True and row.get("simulation_frozen") is True
                    and row.get("effective_frame_cap") == 30 and row.get("optical") == timings[0].get("optical"),
                    "Night timing sample changes its original frame count, camera or isolated-render scope")
            ordered = sorted(values)
            require(all(row.get(key) == ordered[index] for key, index in (
                ("frame_p50_ms", 30), ("frame_p95_ms", 57), ("frame_p99_ms", 59)))
                    and finite_positive(row.get("elapsed_seconds"))
                    and math.isclose(row.get("mean_fps", 0), 60 / row["elapsed_seconds"], rel_tol=1e-10),
                    "Night timing summaries disagree with original raw observations")
    return {"media": media, "observed_convergence_draws": observed,
            "scope": "Original image/hash/convergence/measurement integrity; frozen render observations are not artistic, auditory, shipping CPU or physical-device acceptance."}


def inspect_performance_settings(repo, commit, root, report):
    require(report.get("passed") is True and report.get("native_processes") == 3
            and report.get("engine_sha256") == PROFILE_ENGINE_SHA256 and report.get("engine_unchanged") is True
            and report.get("source_unchanged") is True, "Cold ordinary settings proof is incomplete")
    phases = report.get("phases", [])
    require(isinstance(phases, list) and [row.get("phase") for row in phases] == ["write", "read", "off"],
            "Cold settings proof lacks its three real process phases")
    source_proof = verify_declared_gate_sources(repo, commit, "qa/performance_settings_test.gd", report.get("source_hashes"), "cold settings")
    checks = 0
    for row in phases:
        label = "performance-settings-" + row["phase"]
        native = read_json(one(root, label + ".json")); log = one(root, label + ".log")
        require(row.get("exit_code") == 0 and row.get("clean_log") is True
                and row.get("raw_log_sha256") == digest(log)
                and all(row.get(key) == value for key, value in native.items())
                and row.get("source_hashes") == report["source_hashes"], "Cold process receipt differs from its actual native phase")
        checks += check_report(native, label)
        require_gate_marker(log, "OROM_PERFORMANCE_SETTINGS_PHASE_OK")
        expected = {"show_fps": row["phase"] == "write", "fps": 2 if row["phase"] == "write" else 0, "diagnostics": False}
        require(native.get("saved_settings") == expected, "Cold process did not persist the intended independent setting")
    return {"checks": checks, "processes": 3, "source_proof": source_proof,
            "scope": "Ordinary isolated main-scene configuration persistence, not headless rendering speed."}


def inspect_benchmark_metrics(report):
    raw, flags = report.get("raw_frame_intervals_ms"), report.get("raw_settings_menu_flags")
    require(isinstance(raw, list) and 2 <= len(raw) <= 40000 and all(finite_positive(value) for value in raw)
            and isinstance(flags, list) and len(flags) == len(raw)
            and all(isinstance(value, (int, float)) and not isinstance(value, bool) and value in (0, 1)
                    for value in flags), "Benchmark lacks bounded actual interval/menu samples")
    cap = report.get("initial_state", {}).get("settings", {}).get("effective_frame_cap")
    require(finite_positive(cap) and cap in (30, 60, 120), "Benchmark omits its real initial cap")
    budget = 1000.0 / cap
    for name, flag in (("gameplay", 0), ("menus", 1)):
        samples = [value for value, menu in zip(raw, flags) if menu == flag]
        summary = report.get(name, {})
        require(summary.get("sample_count") == len(samples), "Benchmark sample count differs from raw data: " + name)
        if not samples:
            require(summary.get("available") is False, "Empty menu timing is presented as measured")
            continue
        ordered = sorted(samples); duration = sum(samples)
        nearest = lambda fraction: ordered[max(0, math.ceil(len(ordered) * fraction) - 1)]
        expected = {"duration_seconds": duration / 1000, "average_fps": len(samples) * 1000 / duration,
                    "frame_p50_ms": nearest(.50), "frame_p95_ms": nearest(.95), "frame_p99_ms": nearest(.99),
                    "p99_equivalent_fps": 1000 / nearest(.99), "maximum_frame_ms": ordered[-1],
                    "initial_cap_frame_budget_ms": budget}
        require(summary.get("available") is True and summary.get("quantile_method") == "nearest_rank"
                and all(finite_positive(summary.get(key)) and math.isclose(summary[key], value, rel_tol=1e-6, abs_tol=1e-6)
                        for key, value in expected.items()), "Benchmark summary differs from actual raw intervals: " + name)
        slow = {"slow_frames_over_50_ms": 50, "slow_frames_over_100_ms": 100, "slow_frames_over_250_ms": 250,
                "frames_over_1_5x_initial_cap_budget": budget * 1.5}
        require(all(summary.get(key) == sum(value > threshold for value in samples) for key, threshold in slow.items()),
                "Benchmark stutter counts differ from retained slow frames")
    require(report.get("gameplay", {}).get("sample_count", 0) >= 2, "Benchmark has no real gameplay interval pair")
    return {"raw_intervals": len(raw), "gameplay": report["gameplay"], "menus": report["menus"]}


def inspect_owner_benchmark(report, commit):
    require(report.get("kind") == "owner_operated_shipping_playtest"
            and report.get("timing_source") == "monotonic_rendering_server_frame_post_draw"
            and report.get("presentation_frame_timing", {}).get("available") is False
            and report.get("scenario_source") == "owner_selected_label_not_automatic_activity_verification",
            "Owner benchmark timing or scenario scope is misrepresented")
    require(report.get("build", {}).get("source_commit") == commit
            and report["build"].get("embedded_build_info") is True, "Owner benchmark belongs to an unknown/different build")
    device = report.get("device", {})
    require(device.get("engine") == "4.6.3-stable (official)" and device.get("engine_build") == PROFILE_ENGINE_BUILD
            and device.get("renderer") == "mobile" and device.get("display_server") != "headless"
            and device.get("physical_device_independently_verified") is False
            and report.get("thermal", {}).get("available") is False and report.get("battery", {}).get("available") is False,
            "Software benchmark invents device, battery, thermal or renderer acceptance")
    states = [report.get("initial_state", {}), report.get("final_state", {})]
    observations = report.get("observations", [])
    require(isinstance(observations, list) and observations, "Owner benchmark lacks actual service/context observations")
    states += [row.get("state", {}) for row in observations]
    for state in states:
        shipping = state.get("shipping", {})
        require(shipping.get("inspection") is False and shipping.get("audio_enabled") is True
                and shipping.get("autosave_enabled") is True and shipping.get("beach_ai_processing") is True
                and shipping.get("autosave_error") == "" and shipping.get("autosave_remote_write_blocked") is False
                and state.get("settings", {}).get("time_scale") == 1.0, "Owner benchmark disabled ordinary game services or changed time")
    measured = inspect_benchmark_metrics(report)
    requested = report.get("requested_gameplay_seconds")
    # Godot JSON emits numeric Variants as floating-point numbers (30.0 is
    # the real serialized value). Accept only finite integral choices, never
    # booleans, fractional durations or values outside the shipped menu.
    require(finite_positive(requested) and requested in (30, 60, 120, 300)
            and finite_positive(report.get("wall_duration_seconds")), "Owner benchmark duration contract is absent")
    if report.get("end_reason") == "duration_reached":
        require(report.get("completed_requested_duration") is True
                and measured["gameplay"]["duration_seconds"] >= requested, "Short owner recording is marked complete")
    else:
        require(report.get("end_reason") == "owner_stopped" and report.get("completed_requested_duration") is False,
                "Unexpected or falsely completed owner-style QA recording")
    return measured


def inspect_display_measurement(meter, label):
    """The4Hz label belongs to its own actual render-window observation.

    The newer per-frame readout may legitimately differ. Both windows must
    independently reconstruct their FPS; lag is not grounds to substitute a
    cap or relax the precision of the actual displayed value.
    """
    displayed = meter.get("displayed_measurement", {})
    observed = meter.get("observed_intervals")
    index = displayed.get("observed_index")
    require(finite_positive(observed) and observed == int(observed)
            and finite_positive(index) and index == int(index) and index <= observed,
            "Visible FPS lacks its actual past-or-current display observation")
    for value in (meter, displayed):
        count, span, fps = (value.get(key) for key in ("window_intervals", "window_ms", "fps"))
        require(value.get("warming") is False and finite_positive(count) and count == int(count) and count <= 240
                and finite_positive(span) and finite_positive(fps)
                and math.isclose(fps, count * 1000 / span, rel_tol=1e-6, abs_tol=1e-6),
                "FPS display/current window differs from its counted real intervals")
    require(isinstance(label, str) and label.startswith("FPS: ") and "…" not in label,
            "Visible FPS has no measured text")
    try:
        shown = float(label[5:])
    except ValueError:
        raise Refusal("Visible FPS label is not a real number") from None
    fps = displayed["fps"]
    require(math.isfinite(shown) and abs(shown - fps) <= (.051 if fps < 10 else .501),
            "Actual FPS text differs from the measurement used to draw it")
    return {"displayed_observed_index": index, "latest_observed_index": observed, "displayed_fps": fps}


def inspect_performance_render(repo, commit, root, report):
    require(report.get("renderer") == "mobile" and report.get("source_unchanged") is True,
            "FPS evidence lacks actual unchanged Mobile source")
    proof = read_json(one(root, "performance-render-proof.json"))
    require(proof.get("passed") is True and proof.get("exit_code") == 0 and proof.get("clean_log") is True
            and proof.get("engine_sha256") == PROFILE_ENGINE_SHA256 and proof.get("engine_unchanged") is True
            and proof.get("isolated_user_data") is True and proof.get("inspection_mode") is False and proof.get("fixed_fps") is False
            and proof.get("raw_log_sha256") == digest(one(root, "performance-render.log"))
            and proof.get("native_report_sha256") == digest(one(root, "performance-render.json")),
            "FPS normal-mode wrapper receipt differs from actual native execution")
    views = report.get("views", [])
    require([row.get("label") for row in views] == ["fps-on", "fps-stall", "fps-off", "benchmark-summary"]
            and all(row.get("saved") is True for row in views), "Actual FPS/benchmark UI views are incomplete")
    for view in views[:2]:
        require(view.get("label_visible") is True, "Actual ON/stall FPS label is not visible")
        inspect_display_measurement(view.get("meter", {}), view.get("label_text"))
    require(all(view.get("label_visible") is False for view in views[2:]), "Actual OFF view retains FPS overlay")
    files = report.get("owner_reports", [])
    require([row.get("path") for row in files] == [f"res://build/performance-owner-report-{i}.json" for i in range(2)],
            "Owner-style partial/complete recordings are missing")
    recordings = []
    for index, row in enumerate(files):
        path = one(root, Path(row["path"]).name)
        require(digest(path) == row.get("sha256"), "Owner report raw bytes changed")
        data = read_json(path)
        require(data.get("end_reason") == ("owner_stopped" if index == 0 else "duration_reached"),
                "Owner-style QA omits explicit Stop or duration completion")
        recordings.append(inspect_owner_benchmark(data, commit))
    return {"recordings": recordings, "views": len(views),
            "scope": "Actual ordinary software-rendered FPS GUI and shipping recorder. No physical Galaxy A35 acceptance."}


def inspect_vehicle_audio_lifecycle(report):
    """Require the actual dual-blocker response for both shipped vehicle kinds."""
    require(report.get("mix_rate") == 44100 and report.get("audio_driver") == "Dummy"
            and report.get("max_fps") == 120 and len(report.get("checks", [])) >= 85,
            "Vehicle mixer proof differs from the original native observation")
    patterns = {"focus-before-resume": (True, True, True, False),
                "resume-before-focus": (True, True, True, False),
                "duplicate-pause": (True, True, False, False),
                "duplicate-focus": (True, True, False, False)}
    expected = {(kind, f"{label}-{index}"): blocked
                for kind in ("suv", "pickup") for label, states in patterns.items()
                for index, blocked in enumerate(states)}
    rows = report.get("transitions", [])
    require(isinstance(rows, list) and len(rows) == len(expected),
            "Vehicle lifecycle lacks original notification sequences")
    seen = set(); latencies = []
    for row in rows:
        key = (row.get("kind"), row.get("label"))
        require(key in expected and key not in seen, "Duplicate or unexpected vehicle lifecycle transition")
        seen.add(key); blocked = expected[key]
        require(row.get("expected_blocked") is blocked and row.get("identity", {}).get("passed") is True,
                "Vehicle lifecycle changed its expected blocker or playback identity")
        pcm = row.get("pcm", {})
        require(pcm.get("saved") is True and pcm.get("frames", 0) >= (1024 if blocked else 2048)
                and isinstance(pcm.get("path"), str) and pcm["path"].startswith("res://build/vehicle-audio-focus-candidate-"),
                "Vehicle lifecycle response lacks saved fresh native PCM")
        if blocked:
            ack = row.get("ack", {})
            require(ack.get("acknowledged") is True and ack.get("limit_ms") == 600
                    and row.get("cursor", {}).get("passed") is True
                    and 0 <= pcm.get("peak", -1) <= .00002
                    and finite_positive(ack.get("wall_usec")),
                    "Paused vehicle emits PCM, advances playback or lacks real silence acknowledgement")
            latencies.append(ack["wall_usec"])
        else:
            require(finite_positive(pcm.get("rms")) and pcm["rms"] > .0001,
                    "Fully released vehicle did not resume actual native PCM")
    return {"transitions": len(rows), "vehicle_kinds": ["suv", "pickup"],
            "max_silence_acknowledgement_usec": max(latencies),
            "scope": "Native Dummy mixer, explicit lifecycle notifications; no Android OS dispatch or listening acceptance."}


def inspect_fauna_render(repo, commit, evidence, path, report, mode):
    """Recheck the original launch/completion contract against actual media."""
    stem = path.stem
    launch_path = one(evidence, stem + "-launch.json")
    result_path = one(evidence, stem + "-launch-result.json")
    log_path = one(evidence, stem + "-native.log")
    launch, result = read_json(launch_path), read_json(result_path)
    require(report.get("complete") is True and report.get("label") == "after"
            and report.get("run") == "combined" and report.get("physical_A35") is False
            and report.get("source_commit_supplied_by_runner") == commit
            and report.get("engine_sha256") == PROFILE_ENGINE_SHA256
            and report.get("renderer") == "mobile" and report.get("driver") == "vulkan",
            "Fauna render is not the complete actual-source Mobile candidate")
    require(launch.get("source_commit") == commit and launch.get("mode") == mode
            and launch.get("preflight_only") is False and launch.get("label") == "after"
            and launch.get("segment") == "all" and launch.get("run") == "combined"
            and launch.get("engine_sha256") == PROFILE_ENGINE_SHA256
            and report.get("launch") == launch and report.get("launch_sha256") == digest(launch_path)
            and result.get("launch_sha256") == digest(launch_path)
            and result.get("log_sha256") == digest(log_path)
            and result.get("source_unchanged") is True and result.get("engine_unchanged") is True
            and result.get("returncode") == 0 and result.get("passed") is True,
            "Fauna render launch/result/source linkage is incomplete")
    script = "qa/fauna_quality_" + mode + ".gd"
    body = git(repo, "show", f"{commit}:{script}").decode()
    declaration = re.search(r"var files:Array\[String\]=(\[[^\n]+\])", body)
    require(declaration is not None, "Fauna render loses its declared source inventory")
    tree = source_tree(repo, commit)
    expected = set(json.loads(declaration[1]))
    expected.update(name for name in tree if (
        name.startswith(("game/fauna_quality_", "shaders/fauna_quality_")) and not name.endswith(".uid")
        or name.startswith("assets/audio/fauna/") and not name.endswith(".import")))
    require(set(report.get("source_hashes", {})) == expected,
            "Fauna render omits actual runtime, asset or observer sources")
    sources = verify_source_hashes(repo, commit, report["source_hashes"], "Fauna " + mode)
    expected_launcher = {"tools/fauna_quality_render.py", "tools/local_render.py", script, "project.godot"}
    if mode == "capture" and "qa/fauna_quality_json.gd" in tree:
        expected_launcher.add("qa/fauna_quality_json.gd")
    require(set(launch.get("source_hashes", {})) == expected_launcher,
            "Fauna launcher omits its executable observer, writer or controller sources")
    launch_sources = verify_source_hashes(repo, commit, launch.get("source_hashes"), "Fauna launcher")
    dependency = source_module(repo, commit, "tools/local_render.py")
    previous = sys.modules.get("local_render")
    try:
        sys.modules["local_render"] = dependency
        verifier = source_module(repo, commit, "tools/fauna_quality_render.py")
    finally:
        if previous is None:
            sys.modules.pop("local_render", None)
        else:
            sys.modules["local_render"] = previous
    movie = None
    probe = None
    if mode == "capture":
        require(report.get("segment") == "all" and report.get("encoded_fps") == 15
                and launch.get("fixed_fps") == 15,
                "Fauna movie omits original segments or changes the encoding rate")
        movie = one(evidence, stem + ".avi")
        require(result.get("movie_sha256") == digest(movie), "Fauna movie bytes differ from its native receipt")
        probe = {"returncode": 0, "data": ffprobe(movie)}
    else:
        require(launch.get("fixed_fps") is None and launch.get("movie") == ""
                and report.get("frame_cap") == 0, "Fauna profile is not an uncapped ordinary render")
    checked = verifier.evaluate_result(mode, False, report.get("movie_path", ""), probe,
        path, digest(launch_path), log_path.read_text(), 0, True, True)
    require(checked["passed"], "Independent actual-media Fauna completion verification failed")
    original_report = result.get("final_report", {})
    require(original_report.get("valid") is True
            and all(original_report.get(key) == checked["final_report"].get(key) for key in ("sha256", "bytes")),
            "Fauna report bytes differ from the original completed launch receipt")
    if mode == "capture":
        original_progress = result.get("complete_progress", {})
        require(original_progress.get("valid") is True
                and all(original_progress.get(key) == checked["complete_progress"].get(key) for key in ("sha256", "bytes")),
                "Fauna progress bytes differ from the original completed launch receipt")
    output = {"sources": sources, "launch_sources": launch_sources,
              "completion": checked, "scope": report.get("scope")}
    if movie is not None:
        import numpy as np
        pcm = np.frombuffer(run(["ffmpeg", "-v", "error", "-i", str(movie), "-vn",
            "-f", "f32le", "-acodec", "pcm_f32le", "-"], 180), dtype="<f4")
        require(pcm.size and bool(np.isfinite(pcm).all()), "Invalid Fauna native movie PCM")
        rms, peak = float(np.sqrt(np.mean(pcm ** 2))), float(np.max(np.abs(pcm)))
        require(rms > .000001 and peak < 1, "Fauna native movie mix is silent or clipped")
        output["movie"] = {"sha256": digest(movie), "bytes": movie.stat().st_size,
            "decoded_mix_rms": rms, "decoded_mix_peak": peak,
            "scope": "Actual original engine mix; subjective listening remains separate."}
        require(report.get("cleanup", {}).get("world_freed") is True,
                "Fauna movie left its complete main world alive during finalization")
    else:
        samples = report.get("samples", [])
        require(len(samples) == 6 and {row.get("scenario") for row in samples} == {
            "near-idle", "near-walk", "mid-walk", "far-logical", "near-walk-fog", "remote-near-host-far"},
            "Fauna profile lacks an original focused scenario")
        output["scenarios"] = []
        for row in samples:
            intervals = row.get("raw_frame_intervals_ms", [])
            require(row.get("sample_frames") == 60 and len(intervals) == 60
                    and all(finite_positive(value) for value in intervals)
                    and len(row.get("observations", [])) == 60,
                    "Fauna profile loses actual original frame intervals")
            picture = one(evidence, PurePosixPath(row.get("picture", "")).name)
            require(digest(picture) == row.get("picture_sha256"), "Fauna profile picture differs from its captured bytes")
            output["scenarios"].append({"name": row["scenario"], "frames": len(intervals),
                "elapsed_seconds": sum(intervals) / 1000.0, "picture_sha256": digest(picture)})
    return output


def inspect_required_gates(repo, commit, native, product, soak=None):
    workflow = git(repo, "show", f"{commit}:.github/workflows/android.yml").decode()
    tree = source_tree(repo, commit)
    declared = workflow_gates(workflow)
    declared_pairs = {(r["log"], r["marker"]) for r in declared}
    for script, log, report, marker in REQUIRED_GATES:
        invoked = "res://" + script in workflow
        if not invoked and script in WRAPPED_GATES:
            wrapper = WRAPPED_GATES[script]
            invoked = wrapper in tree and wrapper in workflow and "res://" + script in git(repo, "show", f"{commit}:{wrapper}").decode()
        require(script in tree and invoked, f"Final source lacks required QA invocation: {script}")
        require((log, marker) in declared_pairs, f"Final workflow omits required gate: {marker}")
    logs = []
    log_roots = (native, product) + ((soak,) if soak is not None else ())
    for row in declared:
        matches = [p for root in log_roots for p in root.rglob(PurePosixPath(row["log"]).name) if p.is_file()]
        require(len(matches) == 1, f"Missing/ambiguous declared gate log: {row['log']}")
        logs.append(require_gate_marker(matches[0], row["marker"]))
    reports = {}
    for script, _, name, _ in REQUIRED_GATES:
        evidence = product if name == "npc-obstacles-capture.json" else native
        path = one(evidence, name); report = read_json(path)
        if name == "performance-settings.json":
            reports[name] = inspect_performance_settings(repo, commit, evidence, report)
            reports[name]["sha256"] = digest(path)
            continue
        result = {"checks": check_report(report, name), "sha256": digest(path)}
        if name in ("npc-obstacles.json", "npc-obstacles-capture.json"):
            require(report.get("source_stable") is True, "NPC obstacle gate lacks stable-source proof")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, "qa/npc_obstacles_test.gd", report.get("sources"), name)
        elif name == "steering-grip-quality.json":
            result["source_proof"] = verify_steering_grip_sources(repo, commit, report)
        elif name in ("coast-haze-native.json", "coast-boundary-native.json", "coast-boundary-equivalence.json", "coast-boundary-worker-profile.json", "coast-haze-render.json"):
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_hashes"), name)
            if name != "coast-haze-render.json":
                require(report.get("source_unchanged") is True, f"Native coast gate lacks unchanged-source proof: {name}")
            if name == "coast-boundary-worker-profile.json":
                result["worker_profile"] = inspect_boundary_worker_profile(report)
        elif name in ("night-sky-quality-render.json", "night-sky-deband-render.json"):
            require(report.get("source_unchanged") is True, "Night comparison source changed")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_hashes"), name)
            require(set(report.get("asset_hashes", {})) == {"assets/visual/lighting.hdr"},
                    "Night comparison omitted its original prepared illumination")
            result["asset_proof"] = verify_source_hashes(repo, commit, report["asset_hashes"], name, allow_prepared_assets=True)
            deband = name == "night-sky-deband-render.json"
            require(report.get("reference_commit") == ("97e6a8d45e1b158a74c1a3f31739caa68dc847d5" if deband
                    else "1cefb799ad4b6519b02ead0aded31d546c5cdf31"), "Night baseline identity changed")
            result["night_media"] = inspect_night_media(evidence, report, deband)
        elif name in ("player-startup-native.json", "player-startup-render.json"):
            require(report.get("source_before") == report.get("source_after"), f"Runtime source changed during gate: {name}")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_before"), name)
            result["startup"] = inspect_player_startup(report, name == "player-startup-render.json")
        elif name in ("phone-idle.json", "phone-close-after.json", "orchard-lod.json", "render-work.json", "performance-meter.json", "performance-render.json"):
            require(report.get("source_unchanged") is True, f"New runtime gate lacks unchanged-source proof: {name}")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_hashes"), name)
            if name == "phone-close-after.json":
                result["skin_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("asset_hashes"), name,
                    constant="ASSETS", allow_prepared_assets=True)
        elif name in ("phone-lifecycle-native.json", "phone-lifecycle-render.json", "phone-memory-lifecycle.json"):
            if name == "phone-memory-lifecycle.json":
                require(report.get("fixture_watchdog_retired") is True and report.get("passed") is True
                        and isinstance(report.get("checks"), list) and result["checks"] >= 33,
                        "Incomplete phone memory round, replacement or teardown observations")
            require(report.get("source_unchanged") is True, "Phone lifecycle source changed")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_hashes"), name)
            if name == "phone-lifecycle-render.json":
                require(report.get("renderer") == "mobile", "Phone cancellation must capture actual Mobile frames")
                require(set(report.get("files", [])) == {"res://build/phone-lifecycle-" + item for item in (
                    "foreground.jpg", "replacement.jpg", "background-stop.avi", "video-restart.avi", "world.png")},
                    "Phone lifecycle is missing a real captured media file")
                for filename in ("foreground.jpg", "replacement.jpg"):
                    from PIL import Image
                    with Image.open(one(evidence, "phone-lifecycle-" + filename)) as picture:
                        require(picture.size == (360, 640), "Phone lifecycle JPEG dimensions differ")
                for filename in ("background-stop.avi", "video-restart.avi"):
                    probe = ffprobe(one(evidence, "phone-lifecycle-" + filename))
                    video = [row for row in probe["streams"] if row.get("codec_type") == "video"]
                    require(len(video) == 1 and len(probe["streams"]) == 1
                            and int(video[0]["nb_read_frames"]) >= 2
                            and [video[0]["width"], video[0]["height"]] == [360, 640],
                            "Phone lifecycle video lacks actual decodable silent frames")
        elif name in ("fauna-quality-after-all-combined.json", "fauna-quality-profile-after-combined.json"):
            result["fauna_render"] = inspect_fauna_render(repo, commit, evidence, path, report,
                "capture" if name == "fauna-quality-after-all-combined.json" else "profile")
        elif name == "fauna-quality-audio/results.json":
            require(report.get("source_before") == report.get("source_after")
                    and set(report.get("source_before", {})) == {"game/fauna_quality_audio.gd",
                        "tools/fauna_quality_audio.py", "assets/audio/fauna/manifest.json", "qa/fauna_quality_audio_test.gd"}
                    and report.get("engine_sha256") == PROFILE_ENGINE_SHA256
                    and report.get("audio_driver") == "Dummy",
                    "Fauna audio proof changed or omitted original source/engine inputs")
            result["source_proof"] = verify_source_hashes(repo, commit, report["source_before"], name)
        elif name == "audio-focus-candidate.json":
            require(report.get("source_mode") == "isolated lifecycle candidate"
                    and report.get("source_before") == report.get("source_after")
                    and report.get("assets_before") == report.get("assets_after")
                    and report.get("engine_sha256_before") == PROFILE_ENGINE_SHA256
                    and report.get("engine_sha256_after") == PROFILE_ENGINE_SHA256,
                    "Audio lifecycle gate is not the unchanged candidate with original engine/assets")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_before"), name)
            result["asset_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("assets_before"), name,
                constant="ASSETS", allow_prepared_assets=True)
        elif name == "vehicle-audio-focus-candidate.json":
            require(report.get("source_before") == report.get("source_after")
                    and report.get("assets_before") == report.get("assets_after")
                    and report.get("engine_sha256_before") == PROFILE_ENGINE_SHA256
                    and report.get("engine_sha256_after") == PROFILE_ENGINE_SHA256,
                    "Vehicle audio lifecycle gate changed engine/source/assets")
            result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("source_before"), name)
            expected_assets = {f"assets/{folder}/audio/{item}" for folder in ("vehicles", "rural_vehicle")
                               for item in ("engine.ogg", "tyres.ogg", "horn.ogg", "open.ogg", "latch.ogg", "manifest.json")}
            require(set(report.get("assets_before", {})) == expected_assets,
                    "Vehicle lifecycle proof omits actual SUV/pickup streams")
            result["asset_proof"] = verify_source_hashes(repo, commit, report["assets_before"], name, allow_prepared_assets=True)
            result["lifecycle"] = inspect_vehicle_audio_lifecycle(report)
        elif name in ("cabin-quality.json", "cabin-quality-render.json"):
            require(report.get("source_stable") is True, "Cabin gate lacks stable source proof")
            if name == "cabin-quality.json":
                result["source_proof"] = verify_declared_gate_sources(repo, commit, script, report.get("sources"), name)
            else:
                source = git(repo, "show", f"{commit}:qa/cabin_quality_test.gd").decode()
                declaration = re.search(r"(?m)^const SOURCES=(\[[^\]]*\])", source)
                require(declaration is not None, "Cabin render loses its native source inventory")
                expected = set(json.loads(declaration[1])) | {"game/main.gd", "game/product_world.gd",
                    "game/character_visual.gd", "game/atmosphere.gd", "qa/cabin_quality_capture.gd"}
                require(set(report.get("sources", {})) == expected, "Cabin render omits actual runtime/model inputs")
                result["source_proof"] = verify_source_hashes(repo, commit, report["sources"], name)
                require(report.get("renderer") == "mobile" and report.get("display_server") != "headless",
                        "Cabin views require actual Mobile rendering")
                views = report.get("views", [])
                require(len(views) == 6 and {row.get("view") for row in views} == {
                    "day-idle", "day-driving", "day-steering-turned", "night-lamps-off", "night-lamps-on", "pickup-day"},
                    "Missing original cabin driving/steering/day/night/pickup view")
                media = []
                for row in views:
                    expected_name = "cabin-quality-" + row["view"] + ".png"
                    require(row.get("file") == expected_name and row.get("drawn_frames", 0) >= 3,
                            "Cabin capture lacks actual original draw readiness")
                    if row["view"] != "pickup-day":
                        require(row.get("driver_skin", {}).get("ready") is True,
                                "Cabin capture misses actual first-person wheel contact")
                    media.append(dict(row, path="res://build/" + expected_name))
                result["cabin_media"] = inspect_report_media(evidence, media, name)
        elif "source_before" in report:
            require(report.get("source_before") == report.get("source_after"), f"Runtime source changed during gate: {name}")
            result["source_proof"] = verify_source_hashes(repo, commit, report["source_before"], name, allow_prepared_assets=True)
        elif "source_files" in report:
            result["source_proof"] = verify_source_hashes(repo, commit, report["source_files"], name)
        elif "source_hashes" in report:
            result["source_proof"] = verify_source_hashes(repo, commit, report["source_hashes"], name)
        elif "phone_source_sha256" in report:
            result["source_proof"] = verify_source_hashes(repo, commit, {"game/phone.gd": report["phone_source_sha256"]}, name)
        if name == "grip-after-render.json":
            require(report.get("phase") == "after" and report.get("completed") is True, "Before/incomplete grip evidence cannot prove final correction")
            expected = {"phone-opening", "phone-held", "phone-moving-right", "phone-moving-back", "phone-first-person", "phone-focus", "phone-pocketing", "stone-reaching", "stone-held", "stone-moving", "stone-first-person", "stone-placing"}
            require(expected <= {row.get("id") for row in report.get("views", [])}, "Missing phone/stone transition or first-person grip view")
        if name == "swim-verified-render.json":
            expected = {"shore", "wading", "entry", "stroke", "turn", "treading", "return", "land"}
            require(expected <= {row.get("view") for row in report.get("observations", [])}, "Missing continuous swimming route capture phase")
        result["media"] = inspect_report_media(evidence, report, name)
        if name == "performance-render.json":
            result["shipping_benchmark"] = inspect_performance_render(repo, commit, evidence, report)
        if name == "orchard-lod.json":
            require(report.get("renderer") == "mobile" and report.get("display_server") != "headless",
                    "Orchard instance buffers require an actual renderer; Dummy readbacks are not geometry evidence")
        if name == "phone-close-after.json":
            require(report.get("phase") == "after" and report.get("renderer") == "mobile"
                    and {row.get("view") for row in report.get("samples", [])} == {"home", "camera", "back-contact", "first-person"},
                    "Phone close capture lacks all four actual Mobile views")
            require(len(result["media"]) == 4 and all(row.get("dimensions") == [1280, 720] for row in result["media"].values()),
                    "Phone close images differ from the declared viewport")
        if name == "render-work.json":
            require(report.get("renderer") == "mobile" and report.get("resolution") == [1280, 720]
                    and report.get("reference_commit") == "5ca979591d8760753b10b6f8de190d0eee429306",
                    "Render work evidence has the wrong renderer, viewport or reference")
            require({row.get("stage") for row in report.get("image_pairs", [])} == {
                "water-near-day", "water-blend-day", "water-longitude-seam", "water-rain", "water-fog", "water-night", "orchard-near", "orchard-profile", "orchard-edge"},
                "Render work evidence omits a matched visual condition")
            require(len(result["media"]) == 18 and all(row.get("dimensions") == [1280, 720] for row in result["media"].values()),
                    "Render work requires all eighteen original Mobile images")
            result["measurements"] = inspect_render_work_measurements(report)
            result["readiness"] = inspect_render_settling(evidence, report)
        if name == "player-startup-render.json":
            require(len(result["media"]) == 4 and all(row.get("dimensions") == [1280, 720] for row in result["media"].values()),
                    "Startup first-frame/camera images differ from the declared viewport")
        if name == "coast-haze-render.json":
            labels = {phase + "-" + side for phase in ("far-day", "coast-day", "rain", "fog", "night") for side in ("before", "after")}
            require(report.get("renderer") == "mobile" and {row.get("label") for row in report.get("samples", [])} == labels, "Coast haze capture lacks its matched clear/rain/fog/night views")
            require(set(report.get("files", [])) == {"res://build/coast-haze-" + label + ".png" for label in labels}, "Coast haze file inventory is incomplete")
            require(all(row.get("dimensions") == [1280, 720] for row in result["media"].values()), "Coast haze image dimensions differ")
        if name == "npc-obstacles-capture.json":
            result["observer_movie"] = inspect_npc_movie(evidence, report, commit)
        if name == "coast-surface-render.json":
            from PIL import Image
            for scenario in ("rim-before", "rim-after", "coast-before", "coast-after", "night-before", "night-after"):
                picture = one(native, "coast-surface-" + scenario + ".png")
                with Image.open(picture) as image:
                    image.verify()
                result["media"][picture.name] = {"sha256": digest(picture), "bytes": picture.stat().st_size}
        reports[name] = result
    return {"scope": "Exact-source technical gates and media integrity. This does not assert artistic approval or subjective listening.", "workflow_sha256": hashlib.sha256(workflow.encode()).hexdigest(), "declared_gate_logs": logs, "required_reports": reports}


def inspect_visual_receipt(ci, commit, run_id):
    path = ci / "visual-inspection.json"
    if not path.exists():
        return {"status": "pending", "scope": "Technical verification does not invent visual approval. A reviewer must open actual final images separately."}
    report = read_json(path)
    require(report.get("source_commit") == commit and report.get("run_id") == run_id, "Stale visual inspection receipt")
    reviews = report.get("reviews", [])
    require(isinstance(reviews, list) and reviews, "Empty visual inspection receipt")
    for row in reviews:
        require(isinstance(row, dict) and row.get("source_sha") == commit, "Wrong-source visual review")
        name = str(archive_name(row.get("artifact_relative_path", "")))
        relative = PurePosixPath(name)
        require(relative.parts[0] in ARTIFACTS and relative.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}, "Visual review does not identify a final artifact image")
        image_path = ci.joinpath(*relative.parts)
        require(image_path.is_file() and not image_path.is_symlink() and digest(image_path) == row.get("file_sha256"), f"Reviewed image differs: {name}")
        require(all(isinstance(row.get(key), str) and row[key].strip() for key in ("reviewer", "observed_notes", "accepted_scope", "limitations")), f"Visual review lacks its observed scope/limits: {name}")
    return {"status": "recorded", "sha256": digest(path), "reviews": reviews,
            "scope": "Attributed inspection of these exact images only; no automatic artistic or subjective audio claim."}


def inspect_movie_motion(report, product):
    observations = report.get("motion_samples", [])
    phases = {row.get("phase") for row in observations}
    require({"jump", "wading", "stroke", "treading", "first-person-water", "return", "landed"} <= phases, "Full product movie lacks the new continuous movement route")
    require(any(row.get("phase") == "jump" and row.get("grounded") is False for row in observations), "Movie has no actual airborne jump observation")
    require(any(row.get("phase") == "stroke" and row.get("swimming") is True and row.get("grounded") is False for row in observations), "Movie has no unsupported swimmer observation")
    require(any(row.get("phase") == "first-person-water" and row.get("first_person") is True and row.get("water_y") is not None and row.get("camera_y", -math.inf) > row["water_y"] for row in observations), "Movie has no clear first-person water camera")
    contacts = report.get("contact_events", [])
    require(sum(row.get("surface") == "water" for row in contacts) >= 2 and any(row.get("surface") not in (None, "water") for row in contacts), "Movie lacks actual dry/water sound-trigger observations")
    images = {}
    for name in ("jump-airborne", "jump-landed", "wading", "swimming", "treading", "water-first-person", "water-return", "shore-return"):
        path = one(product, "gameplay-" + name + ".png")
        from PIL import Image
        with Image.open(path) as image:
            image.verify()
        images[path.name] = {"sha256": digest(path), "bytes": path.stat().st_size}
    return {"phases": sorted(phases), "observations": len(observations), "contact_events": len(contacts), "stills": images,
            "scope": "Real route and captured engine mix; phase assertions and numerical PCM do not replace subjective visual/audio inspection."}


def scan_logs(root: Path, workflow=False):
    paths = [root] if root.is_file() else sorted(p for p in root.rglob("*") if p.is_file() and (p.suffix == ".log" or p.name == "logcat.txt" or p.name.startswith("voice-logcat")))
    results = []
    for path in paths:
        lines = path.read_text(errors="replace").splitlines()
        # Raw logcat includes all Android processes, including Google services
        # failing their external requests during the intentional offline test.
        # Attribute parsed records to the observed game PIDs; keep other
        # process errors verbatim and separately classified, never erase them.
        logcat = re.compile(r"^\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d+\s+(\d+)\s+\d+\s+([VDIWEF])\s+([^:]+):\s*(.*)$")
        parsed = [logcat.match(line) for line in lines]
        game_pids = {row[1] for row in parsed if row and row[3].strip().lower() in {"godot", "orom"}}
        for row in parsed:
            if row and row[3].strip() == "ActivityManager":
                started = re.search(r"Start proc (\d+):com\.orom\.stillwaters(?:[/ :]|$)", row[4])
                if started: game_pids.add(started[1])
        critical = re.compile(r"SCRIPT ERROR|Parse Error|Shader compilation failed|FATAL EXCEPTION|Fatal signal|ObjectDB instances leaked|resources still in use|ANR in com\.orom\.stillwaters", re.I)
        external_messages = []
        for number, line in enumerate(lines, 1):
            if RUNTIME_ERRORS.search(line):
                clean = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", line)
                clean = re.sub(r"^\d{4}-\d{2}-\d{2}T[0-9:.]+Z\s+", "", clean).strip()
                if workflow and re.match(r"^(?:if\s+)?grep\s+-Ei\s+(['\"])[^\n]+\1\s+", clean):
                    # Only a literal command at the start of a printed shell
                    # line. An engine error mentioning grep/re.search is still
                    # an error, including errors later in the same raw log.
                    continue
                row = parsed[number - 1]
                if (game_pids and row and row[1] not in game_pids
                        and row[3].strip().lower() not in {"godot", "orom"}
                        and row[2] != "F" and not critical.search(line)):
                    external_messages.append({"line": number, "process_id": int(row[1]), "severity": row[2], "tag": row[3].strip(), "message": row[4], "classification": "Different Android process; raw message retained and not classified as a game error"})
                    continue
                raise Refusal(f"Runtime error in {path}:{number}: {line[:350]}")
        results.append({"file": str(path.name if root.is_file() else path.relative_to(root)), "sha256": digest(path), "bytes": path.stat().st_size, "observed_game_process_ids": sorted(map(int,game_pids)), "classified_external_process_messages": external_messages})
    require(results, f"No raw runtime logs under {root}")
    return results


def ffprobe(path):
    return json.loads(run(["ffprobe", "-v", "error", "-count_frames", "-show_streams", "-show_format", "-of", "json", str(path)]))


def inspect_movie(path, media, *, minimum_rms=.001):
    require(media.get("passed") is True and media.get("output", {}).get("sha256") == digest(path) and media["output"].get("bytes") == path.stat().st_size, "Native movie hash/length mismatch")
    probe = ffprobe(path)
    video = [s for s in probe["streams"] if s["codec_type"] == "video"]
    audio = [s for s in probe["streams"] if s["codec_type"] == "audio"]
    require(len(video) == 1 and len(audio) == 1, "Native movie must contain real video and audio")
    v, a = video[0], audio[0]
    require(v["codec_name"] == "h264" and a["codec_name"] == "aac", "Unexpected native movie codecs")
    require(int(v["nb_read_frames"]) == int(media["video"]["frames"]) and v["width"] == media["video"]["width"] and v["height"] == media["video"]["height"], "Native movie frame/dimension mismatch")
    require(abs(float(probe["format"]["duration"]) - float(media["video"]["duration_seconds"])) < .15, "Native movie duration mismatch")
    import numpy as np
    pcm = np.frombuffer(run(["ffmpeg", "-v", "error", "-i", str(path), "-vn", "-f", "f32le", "-acodec", "pcm_f32le", "-"], 180), dtype="<f4")
    require(pcm.size and bool(np.isfinite(pcm).all()), "Invalid native movie audio")
    rms, peak = float(np.sqrt(np.mean(pcm ** 2))), float(np.max(np.abs(pcm)))
    require(rms > minimum_rms and peak < 1, "Native movie audio is silent or clipped")
    return {"sha256": digest(path), "bytes": path.stat().st_size, "video_frames": int(v["nb_read_frames"]), "duration_seconds": float(probe["format"]["duration"]), "dimensions": [v["width"], v["height"]], "audio_codec": a["codec_name"], "decoded_audio_rms": rms, "decoded_audio_peak": peak, "scope": "Native-engine mix; no physical speaker or LAN acoustic certification"}


def inspect_npc_movie(root, capture, commit):
    media = read_json(one(root, "npc-obstacles-media.json"))
    require(media.get("source_commit") == commit, "NPC observer movie records another source")
    require(Path(str(media.get("input", {}).get("file", ""))).name == "npc-obstacles.avi"
            and Path(str(media.get("output", {}).get("file", ""))).name == "OROM-NPC-obstacles.mp4"
            and media.get("audio_source") == "Original Godot MovieMaker master mix retained, no external soundtrack", "NPC movie lacks its distinct native capture/mix provenance")
    require(capture.get("renderer") == "mobile" and capture.get("encoded_fps") == 20
            and type(capture.get("frames_observed")) is int and capture["frames_observed"] > 0
            and media.get("video", {}).get("encoded_fps") == 20, "NPC capture/encoding cadence differs")
    require(type(capture.get("arrival_frame")) is int and capture["arrival_frame"] > 0
            and type(capture.get("closing_frames")) is int and capture["closing_frames"] >= 20
            and capture["arrival_frame"] + capture["closing_frames"] == capture["frames_observed"], "NPC observer lacks its completed-goal/closing phase boundary")
    observations = capture.get("samples")
    require(isinstance(observations, list) and observations, "NPC movie lacks actual route observations")
    previous = -1
    for row in observations:
        frame = row.get("frame")
        require(type(frame) is int and previous < frame <= capture["arrival_frame"]
                and isinstance(row.get("seconds"), (int, float)) and math.isclose(row["seconds"], frame / 20, abs_tol=1e-6), "NPC observation frame/time sequence is inconsistent")
        previous = frame
    # The encoder's existing numerical floor is used for this additional quiet
    # observer clip. The primary gameplay movie retains its stricter .001 floor.
    movie = inspect_movie(one(root, "OROM-NPC-obstacles.mp4"), media, minimum_rms=.00001)
    require(movie["dimensions"] == [1280, 720] and movie["duration_seconds"] > 15
            and movie["video_frames"] - capture["frames_observed"] == 8
            and math.isclose(movie["video_frames"] / movie["duration_seconds"], 20, abs_tol=.02), "NPC encoded frames/duration do not cover its observed route")
    from PIL import Image
    pictures = {}
    for view in ("start", "waiting", "detour", "arrived"):
        path = one(root, "npc-obstacles-" + view + ".png")
        with Image.open(path) as image:
            image.load()
            require(image.size == (1280, 720), "NPC observer still dimensions differ")
        pictures[path.name] = {"sha256": digest(path), "bytes": path.stat().st_size}
    return {"movie": movie, "media_report_sha256": digest(one(root, "npc-obstacles-media.json")),
            "observed_frames": capture["frames_observed"], "arrival_frame": capture["arrival_frame"], "closing_frames": capture["closing_frames"],
            "additional_movie_frames": movie["video_frames"] - capture["frames_observed"],
            "route_observations": len(observations), "stills": pictures,
            "scope": "Actual staged observer route and original numerical engine mix. Goal observations stop at arrival; the known eight MovieMaker teardown frames follow the report, verified in the completed native capture. No real-time device or subjective listening claim."}


def inspect_phone_media(native):
    from PIL import Image
    import numpy as np
    report = read_json(one(native, "phone-render.json")); check_report(report, "phone-render.json")
    videos = [r for r in report.get("media", []) if r.get("type") == "video"]
    photos = [r for r in report.get("media", []) if r.get("type") == "photo"]
    require(len(videos) == 1 and len(photos) >= 2, "Phone render lacks real photo/video records")
    pictures = []
    for filename in ("phone-camera-rear.jpg", "phone-camera-selfie.jpg"):
        path = one(native, filename)
        with Image.open(path) as image:
            image.load()
            require(any(image.size == (p["width"], p["height"]) for p in photos), f"Phone image dimensions mismatch: {filename}")
            require(float(np.asarray(image.convert("RGB")).std()) > 1, f"Blank phone image: {filename}")
            pictures.append({"file": filename, "dimensions": list(image.size), "bytes": path.stat().st_size, "sha256": digest(path)})
    path = one(native, "phone-camera-video.avi"); probe = ffprobe(path)
    video = [s for s in probe["streams"] if s["codec_type"] == "video"]
    row = videos[0]
    require(len(video) == 1 and all(s["codec_type"] != "audio" for s in probe["streams"]) and row.get("audio") is False, "Phone AVI must be honestly labelled silent")
    require(video[0]["codec_name"] == "mjpeg" and int(video[0]["nb_read_frames"]) == row["frames"], "Phone AVI frame/codec mismatch")
    require(abs(float(probe["format"]["duration"]) - float(row["duration"])) < .20, "Phone AVI duration mismatch")
    return {"photos": pictures, "video": {"file": path.name, "sha256": digest(path), "bytes": path.stat().st_size, "frames": int(video[0]["nb_read_frames"]), "duration_seconds": float(probe["format"]["duration"]), "dimensions": [video[0]["width"], video[0]["height"]], "audio": False}, "scope": "Actual in-phone captures, separate from native gameplay MP4"}


def profile_valid(report, commit, label):
    require(report.get("source_commit") == commit and report.get("physical_A35") is False, f"Wrong source/platform profile: {label}")
    rows = report.get("samples", [])
    require(rows, f"Empty profile: {label}")
    names = [r.get("scenario") for r in rows]
    require(all(isinstance(n, str) and n for n in names) and len(names) == len(set(names)), f"Invalid profile scenarios: {label}")
    for row in rows:
        require(int(row.get("sample_frames", 0)) > 0, f"Empty profile sample: {label}")
        for key in ("frame_p50_ms", "frame_p95_ms", "mean_fps"):
            v = row.get(key)
            require(isinstance(v, (int, float)) and math.isfinite(v) and v > 0, f"Invalid {key}: {label}")


def profile_file_inventory(value, label, *, assets=False):
    require(isinstance(value, dict) and value, f"Missing file inventory: {label}")
    for name, entry in value.items():
        relative = archive_name(name)
        require(not assets or relative.parts[0] == "assets", f"Non-asset in inventory: {label}/{name}")
        require(isinstance(entry, dict) and type(entry.get("bytes")) is int and entry["bytes"] >= 0
                and re.fullmatch(r"[0-9a-f]{64}", str(entry.get("sha256", ""))), f"Invalid file fingerprint: {label}/{name}")


def inspect_profile_runtime_context(report, engine_sha256, label):
    """A DEFAULT label is accepted only with this observed pinned engine.

    The space and body direct-state classes distinguish the actually running
    Godot implementation from Jolt; retaining the raw setting avoids claiming
    that the historic project configuration was edited to match the new one.
    """
    observed = {"space_state_class": "GodotPhysicsDirectSpaceState3D", "body_state_class": "GodotPhysicsDirectBodyState3D"}
    scope = {"inspection_mode": True, "excludes": ["persistence_autosave", "ambient_soundscape", "vehicle_audio"],
             "full_shipping_cpu_audio_benchmark": False}
    require(engine_sha256 == PROFILE_ENGINE_SHA256 and report.get("engine") == "4.6.3-stable (official)"
            and report.get("engine_build_hash") == PROFILE_ENGINE_BUILD,
            f"Paired {label} effective physics lacks the exact verified engine/build")
    require(report.get("physics_backend_setting") in ("DEFAULT", "GodotPhysics3D")
            and report.get("physics_backend_observed") == observed and report.get("physics_threaded") is False,
            f"Paired {label} effective physics is not observed GodotPhysics3D")
    require(report.get("inspection_scope") == scope, f"Paired {label} benchmark inspection scope differs or is missing")
    native = {"raw_setting": report["physics_backend_setting"], "observed": observed,
              "engine_build_hash": PROFILE_ENGINE_BUILD, "threaded": False}
    return {"raw_setting": report["physics_backend_setting"], "effective_implementation": "GodotPhysics3D",
            "observed_classes": observed, "engine_build_hash": PROFILE_ENGINE_BUILD,
            "physics_threaded": False, "inspection_scope": scope, "native_observation": native}


def inspect_comparator_profiles(args, historical):
    """Validate the paired tool's actual format, never rename older evidence.

    The historical packet anchors preserved 0.4 raw assets and its external
    sampler. Its old timings are not substituted for either new engine run.
    """
    root = args.local_profile_dir
    proof_path = root / "source-proof.json"
    proof = read_json(proof_path)
    require(proof.get("passed") is True and proof.get("baseline_commit") == BASELINE_COMMIT
            and proof.get("current_commit") == args.commit, "Paired profile is unfinished or records another source")
    require(historical is not None and args.baseline_dir is not None, "Paired profile needs its preserved historical baseline packet")
    before = read_json(root / "before.json")
    final_fields = {"passed", "outputs", "baseline_profile", "current_profile", "engine_sha256_after", "physics_backend_evidence"}
    final_fields.update(key + "_after" for key in ("baseline_source", "current_source", "baseline_assets", "current_assets", "backend_files"))
    require(before == {key: value for key, value in proof.items() if key not in final_fields}, "Paired before/after receipt fields differ")
    source_checks = {}
    for label, commit in (("baseline", BASELINE_COMMIT), ("current", args.commit)):
        source = proof.get(label + "_source_before")
        require(source == proof.get(label + "_source_after"), f"Paired {label} source changed during capture")
        require(isinstance(source, dict) and set(source) == set(source_tree(args.repo, commit)), f"Paired {label} source inventory is not the complete selected Git tree")
        profile_file_inventory(source, label + " source")
        require(all(isinstance(row.get("blob"), str) for row in source.values()), f"Missing paired {label} Git blob identities")
        source_checks[label] = verify_source_hashes(args.repo, commit, source, "paired " + label)
        assets = proof.get(label + "_assets_before")
        require(assets == proof.get(label + "_assets_after"), f"Paired {label} raw assets/import settings changed")
        profile_file_inventory(assets, label + " assets", assets=True)
        tracked_assets = {name for name in source if name.startswith("assets/")}
        require(tracked_assets <= set(assets), f"Paired {label} omits tracked raw assets/import settings")
        for name in tracked_assets:
            require(assets[name] == {key: source[name][key] for key in ("bytes", "sha256")}, f"Paired {label} asset differs from its Git source: {name}")
    require(proof["baseline_assets_before"] == historical.get("all_asset_files_after"), "Paired 0.4 raw assets differ from the retained baseline packet")
    for name, field in (("assets/visual/lighting.hdr", "hdr_after"), ("assets/visual/lighting.hdr.import", "hdr_import_after")):
        require(proof["baseline_assets_before"].get(name) == historical.get(field)
                and isinstance(historical.get(field), dict) and historical[field].get("bytes", 0) > 0, "Paired baseline HDR source/import is missing or changed")
    wrapper = git(args.repo, "show", f"{args.commit}:tools/local_render.py").decode()
    pin = re.search(r"(?m)^ENGINE_SHA256\s*=\s*['\"]([0-9a-f]{64})['\"]", wrapper)
    require(pin is not None and pin[1] == PROFILE_ENGINE_SHA256
            and proof.get("engine_sha256_before") == PROFILE_ENGINE_SHA256
            and proof.get("engine_sha256_after") == PROFILE_ENGINE_SHA256, "Paired profile did not retain the pinned official engine binary")
    backend = proof.get("backend_files_before")
    require(isinstance(backend, dict) and backend == proof.get("backend_files_after"), "Paired native backend changed")
    for name, sha in backend.items():
        require(isinstance(name, str) and PurePosixPath(name).is_absolute() and "\x00" not in name
                and re.fullmatch(r"[0-9a-f]{64}", str(sha)), "Invalid explicit native-backend fingerprint")
    if backend:
        require(any(name.endswith(".json") for name in backend) and any(not name.endswith(".json") for name in backend), "Explicit Vulkan ICD lacks its library fingerprint")
    historical_path = args.baseline_dir / "profile04-engine46-source-proof.json"
    old_harness_path = args.baseline_dir / "profile04-external-harness.gd"
    require(digest(historical_path) == proof.get("historical_baseline_proof_sha256")
            and old_harness_path.is_file() and not old_harness_path.is_symlink()
            and digest(old_harness_path) == historical.get("external_harness_sha256")
            and digest(old_harness_path) == proof.get("historical_baseline_harness_sha256"), "Paired profile changed or substituted historical evidence/harness")
    outputs = proof.get("outputs")
    profile_file_inventory(outputs, "paired outputs")
    required = {"before.json", "baseline04.json", "current.json", "baseline04.log", "current.log", "baseline04-harness.gd", "current-harness.gd", "baseline04-runner.py", "current-runner.py"}
    require(required <= set(outputs) and "source-proof.json" not in outputs, "Paired profile output inventory is incomplete")
    require(all(path.is_file() and not path.is_symlink() for path in root.iterdir()), "Paired output contains a directory/link")
    require(set(outputs) == {path.name for path in root.iterdir()} - {"source-proof.json"}, "Paired output inventory has missing or unlisted files")
    for name, entry in outputs.items():
        require(PurePosixPath(name).name == name and not secret_path(name), "Unsafe paired output filename")
        path = root / name
        require(path.stat().st_size == entry["bytes"] and digest(path) == entry["sha256"], f"Paired output bytes changed: {name}")
    # The copied harness is permitted to redirect filenames/add metadata only.
    # Reconstruct it with the exact selected tool, so a matching self-reported
    # hash alone cannot bless altered samples, settings or staged scene setup.
    comparator = source_module(args.repo, args.commit, "tools/profile_compare.py")
    original_current = git(args.repo, "show", f"{args.commit}:qa/profile_route.gd").decode()
    original_baseline = old_harness_path.read_text()
    require(hashlib.sha256(original_current.encode()).hexdigest() == proof.get("source_profiler_sha256"), "Paired sampler does not match the selected Git profiler")
    require(comparator.measurement_code(original_current) == comparator.measurement_code(original_baseline), "Paired coast measurement operations differ")
    def coast_setup(text):
        pieces = text.split("func _run() -> void:", 1)
        require(len(pieces) == 2 and 'await sample("coast")' in pieces[1], "Unrecognized coast setup in paired harness")
        return pieces[1].split('await sample("coast")', 1)[0]
    require(coast_setup(original_current) == coast_setup(original_baseline), "Paired coast scene/camera/settings setup differs")
    output_directory = None
    for label, original, commit, field in (("baseline04", original_baseline, BASELINE_COMMIT, "baseline"), ("current", original_current, args.commit, "current")):
        path = root / (label + "-harness.gd")
        require(digest(path) == proof.get(field + "_harness_sha256"), f"Paired {label} external harness changed")
        text = path.read_text()
        matches = re.findall(r'FileAccess\.open\(("(?:[^"\\]|\\.)*"),\s*FileAccess\.WRITE\)', text)
        require(len(matches) == 1, f"Paired {label} harness report destination is ambiguous")
        target = Path(json.loads(matches[0]))
        require(target.is_absolute() and target.name == label + ".json", f"Unexpected paired {label} output destination")
        require(output_directory is None or target.parent == output_directory, "Paired harnesses did not write one shared output directory")
        output_directory = target.parent
        require(text == comparator.external_harness(original, output_directory, label, commit), f"Paired {label} harness changed measurement/scene operations")
    reports = {label: read_json(root / (label + ".json")) for label in ("baseline04", "current")}
    old, new = reports["baseline04"], reports["current"]
    require(old == proof.get("baseline_profile") and new == proof.get("current_profile"), "Paired standalone and receipt reports disagree")
    require(proof.get("renderer") in ("mobile", "gl_compatibility"), "Unknown paired renderer")
    for key in ("engine", "renderer", "adapter", "resolution", "quality", "physics_ticks", "platform"):
        require(key in old and old[key] == new.get(key), f"Paired profiling conditions differ: {key}")
    runtime_context = {label: inspect_profile_runtime_context(report, proof["engine_sha256_before"], label)
                       for label, report in reports.items()}
    physics_evidence = proof.get("physics_backend_evidence")
    require(isinstance(physics_evidence, dict)
            and physics_evidence.get("baseline") == runtime_context["baseline04"]["native_observation"]
            and physics_evidence.get("current") == runtime_context["current"]["native_observation"]
            and physics_evidence.get("engine_sha256") == PROFILE_ENGINE_SHA256
            and isinstance(physics_evidence.get("basis"), str) and physics_evidence["basis"].strip(),
            "Paired effective-physics receipt disagrees with the observed implementations")
    require(old["renderer"] == proof["renderer"] and old["engine"] == "4.6.3-stable (official)"
            and old["platform"] == "Linux" and old["resolution"] == [1280, 720]
            and isinstance(old["adapter"], str) and old["adapter"]
            and all(isinstance(old[key], str) and old[key] for key in ("quality", "physics_backend_setting"))
            and type(old["physics_ticks"]) is int and old["physics_ticks"] > 0, "Paired actual engine/backend/settings are invalid")
    from PIL import Image
    for label, commit in (("baseline04", BASELINE_COMMIT), ("current", args.commit)):
        report = reports[label]
        profile_valid(report, commit, "paired " + label)
        require(report.get("label") == label and report["samples"][0]["scenario"] == "coast", f"Paired {label} lacks its real first coast sample")
        log = root / (label + ".log")
        scan_logs(log); require_gate_marker(log, "OROM_PROFILE_OK " + label)
        lines = [re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", line).strip() for line in log.read_text().splitlines()]
        for phase in ("BEFORE", "AFTER"):
            require(lines.count("OROM_LOCAL_ENGINE_" + phase + " sha256=" + PROFILE_ENGINE_SHA256) == 1, f"Paired {label} lacks actual engine integrity {phase.lower()}")
        physics_rows = [json.loads(line.removeprefix("OROM_PROFILE_PHYSICS ")) for line in lines if line.startswith("OROM_PROFILE_PHYSICS ")]
        require(physics_rows == [runtime_context[label]["native_observation"]], f"Paired {label} raw physics observation differs from its report")
        rendered = [line for line in lines if re.match(r"^(?:Vulkan .* - (?:Forward )?Mobile|OpenGL API .* - Compatibility) - Using Device", line)]
        require(len(rendered) == 1 and ((rendered[0].startswith("Vulkan ")) == (proof["renderer"] == "mobile"))
                and report["adapter"] in rendered[0], f"Paired {label} raw renderer/adapter differs from its report")
        samples = [json.loads(line.removeprefix("OROM_PROFILE_SAMPLE ")) for line in lines if line.startswith("OROM_PROFILE_SAMPLE ")]
        expected = [{key: value for key, value in row.items() if key != "staged_load_and_sample_wall_ms"} for row in report["samples"]]
        require(samples == expected, f"Paired {label} raw timing samples differ from its report")
        for row in report["samples"]:
            elapsed = row.get("elapsed_seconds")
            require(isinstance(elapsed, (int, float)) and math.isfinite(elapsed) and elapsed > 0
                    and row["sample_frames"] == 60 and math.isclose(row["mean_fps"], 60 / elapsed, rel_tol=1e-6)
                    and row["frame_p95_ms"] >= row["frame_p50_ms"]
                    and isinstance(row.get("render_scale"), (int, float)) and 0 < row["render_scale"] <= 2, f"Paired {label} has inconsistent timing/scale: {row['scenario']}")
            name = label + "-" + row["scenario"] + ".png"
            require(name in outputs, f"Paired {label} has no hashed scenario image: {row['scenario']}")
            with Image.open(root / name) as image:
                image.load()
                require(image.format == "PNG" and image.size == tuple(report["resolution"])
                        and max(hi - lo for lo, hi in image.convert("RGB").getextrema()) >= 20, f"Blank/invalid paired scenario image: {name}")
    for key in ("sample_frames", "render_scale"):
        require(old["samples"][0][key] == new["samples"][0][key], f"Paired coast sample settings differ: {key}")
    files = [(root / name, "paired-current-0.4/" + name) for name in sorted(outputs) if evidence_file_allowed(name)]
    files.append((proof_path, "paired-current-0.4/source-proof.json"))
    return {"comparison_available": True, "format": "profile_compare.source-proof",
            "current": new, "baseline_0_4_same_engine_evaluation": old, "current_source_proof": proof,
            "verified_source_inventories": source_checks, "same_engine_version": True, "same_engine_binary": True,
            "same_renderer": True, "same_effective_physics": True, "runtime_context": runtime_context,
            "same_measurement_and_coast_setup": True, "output_sha256": digest(proof_path),
            "limitations": "Fresh sequential paired coast samples on the recorded shared-host software backend; original 0.4 source and recorded prepared assets retained. Inspection mode disables autosave, ambient playback and vehicle audio, so this is not complete shipping CPU cost. No A35 FPS, causal speedup, battery/thermal or controlled memory-saving claim. Generated asset/backend fingerprints are recorded inputs, not additional Git blobs."}, files


def inspect_local_profiles(args):
    files = []
    result = {"comparison_available": False, "limitations": "Short shared-host software samples; renderer/cache preparation differ where documented. No A35 FPS, thermal/battery or controlled memory saving is inferred."}
    paired = args.local_profile_dir is not None and any((args.local_profile_dir / name).exists() for name in ("source-proof.json", "before.json", "baseline04.json", "current.json"))
    historical = None
    if args.local_profile_dir is not None and not paired:
        root = args.local_profile_dir
        path = root / f"profile-{args.commit[:7]}.json"
        after = read_json(path); profile_valid(after, args.commit, str(path))
        proof_path = root / f"profile-source-{args.commit[:7]}.json"; proof = read_json(proof_path)
        require(proof.get("source_commit") == args.commit and proof.get("verified_against_git_tree") is True and proof.get("unchanged_after_capture") is True and proof.get("files"), "Local profile lacks exact-source before/after proof")
        tree = source_tree(args.repo, args.commit)
        required = {name for name in tree if name.startswith(("game/", "assets/", "shaders/")) or name in ("project.godot", "export_presets.cfg", "qa/profile_route.gd", "tools/local_render.py")}
        require(required <= set(proof["files"]), "Profile source proof omits tracked runtime/configuration files")
        verify_source_hashes(args.repo, args.commit, proof["files"], "local profile")
        files += [(path, "local-current/" + path.name), (proof_path, "local-current/" + proof_path.name)]
        log = root / f"profile-{args.commit[:7]}.log"; scan_logs(log)
        files.append((log, "local-current/" + log.name))
        for row in after["samples"]:
            image = root / ("profile-" + row["scenario"] + ".png")
            require(image.is_file(), f"Missing local profile image: {image}")
            files.append((image, "local-current/" + image.name))
        result["current"] = after; result["current_source_proof"] = proof
    if args.baseline_dir is not None:
        root = args.baseline_dir; path = root / "profile04-engine46.json"
        before = read_json(path); profile_valid(before, BASELINE_COMMIT, str(path))
        proof = read_json(root / "profile04-engine46-source-proof.json")
        historical = proof
        require(proof.get("source_commit") == BASELINE_COMMIT and proof.get("has_run") is True and proof.get("source_unchanged_after_capture") is True and proof.get("engine_unchanged") is True, "0.4 baseline lacks preserved source/engine proof")
        require(digest(path) == proof.get("profile_sha256") and digest(root / "profile04-engine46-coast.png") == proof.get("capture_sha256"), "0.4 baseline file hashes differ")
        require(proof.get("all_assets_unchanged_after_capture") is True and proof.get("tracked_source_sha256_before") == proof.get("tracked_source_sha256_after") and proof.get("all_assets_sha256_before") == proof.get("all_assets_sha256_after"), "0.4 source/assets changed during profiling")
        require(proof.get("engine_sha256_before") == proof.get("engine_sha256_after") and re.fullmatch(r"[0-9a-f]{64}", str(proof.get("engine_sha256_after", ""))), "0.4 engine identity differs")
        require(proof.get("hdr_before") == proof.get("hdr_after") and proof.get("hdr_import_before") == proof.get("hdr_import_after") and proof.get("hdr_before", {}).get("bytes", 0) > 0, "0.4 HDR source/import is missing or changed")
        require(set(proof.get("tracked_files", {})) == set(source_tree(args.repo, BASELINE_COMMIT)), "0.4 tracked-source proof is incomplete")
        verify_source_hashes(args.repo, BASELINE_COMMIT, proof["tracked_files"], "historical 0.4 profile")
        log = root / "profile04-engine46-run.log"
        require(digest(log) == proof.get("raw_log_sha256"), "0.4 raw profile log hash differs")
        scan_logs(log)
        for path in sorted(root.glob("profile04-engine46*")):
            if path.is_file() and evidence_file_allowed(path.name):
                files.append((path, "historical-0.4/" + path.name))
        result["baseline_0_4_same_engine_evaluation"] = before
        if "current" in result:
            current = result["current"]
            engine = before.get("engine") == current.get("engine")
            renderer = before.get("renderer") == current.get("renderer")
            binary = proof.get("engine_sha256_after") == result["current_source_proof"].get("engine_sha256_before_and_after")
            result.update({"comparison_available": engine and renderer and binary, "same_engine_version": engine, "same_engine_binary": binary, "same_renderer": renderer})
    if paired:
        old_result = result.get("baseline_0_4_same_engine_evaluation")
        result, paired_files = inspect_comparator_profiles(args, historical)
        result["historical_0_4_retained_packet"] = old_result
        files += paired_files
    return result, files


def inspect_voice(voice):
    count = check_report(voice, "android-voice-report.json")
    require(voice.get("runtime_log_captured") is True and voice.get("runtime_errors") == [] and not voice.get("error") and voice.get("offline_restored") is True and voice.get("synthetic_voice_injected") is False, "Android voice log/isolation failed")
    require(voice.get("capture_status") == "verified_virtual_native_input" and voice.get("native_capture_verified") is True and voice.get("native_calls_verified") == 2 and voice.get("native_capture_restart_verified") is True and voice.get("permission_dialog_tapped") is True, "Two actual permitted native capture cycles must be proven")
    require(voice.get("physical_microphone_tested") is False and voice.get("acoustic_quality_tested") is False, "Unexpected physical acoustic claim in emulator report")
    peer = voice.get("callee", {}); calls = peer.get("calls", [])
    require(peer.get("invalid_packets") == 0 and peer.get("synthetic_audio_sent") is False and len(calls) == 2 and peer.get("received_bytes") == peer.get("received_packets", 0) * 440, "Invalid/synthetic callee PCM proof")
    for number, call in enumerate(calls, 1):
        require(call.get("index") == number and call.get("active") is True and call.get("ended") is True and call.get("received_packets", 0) >= 10 and call.get("received_bytes") == call["received_packets"] * 440, f"Missing fresh native PCM on call {number}")
        require(isinstance(call.get("packets_at_start"), int) and isinstance(call.get("packets_at_end"), int)
                and call["packets_at_end"] - call["packets_at_start"] == call["received_packets"], f"Call {number} packet delta is inconsistent")
    require(calls[1]["packets_at_start"] >= calls[0]["packets_at_end"], "Second call reused earlier packet totals")
    require(sum(call["received_packets"] for call in calls) == peer["received_packets"]
            and sum(call["received_bytes"] for call in calls) == peer["received_bytes"], "Per-call PCM totals disagree with receiver")
    observations = []
    for second in (False, True):
        observed = [r for r in voice.get("timeline", []) if ("second" in str(r.get("event", ""))) == second and r.get("microphone_active") is True and r.get("microphone_player_playing") is True and r.get("microphone_capture_available") is True and r.get("microphone_permission_granted") is True and r.get("microphone_capture_pushed_frames", 0) > 0 and r.get("lan_call_state") == "active" and r.get("audio_driver") not in (None, "", "Dummy")]
        require(observed, f"No positive native capture buffer on call {2 if second else 1}")
        observations.append(max(observed, key=lambda r: r["microphone_capture_pushed_frames"]))
    return {"checks": count, "native_calls": 2, "received_packets": peer["received_packets"], "received_bytes": peer["received_bytes"], "capture_observations": observations, "physical_microphone_tested": False, "acoustic_quality_tested": False, "synthetic_pcm_injected": False}


def inspect_android_performance(repo, commit, root):
    require("tools/android_performance_test.py" in git(repo, "show", f"{commit}:tools/android_playtest.sh").decode(),
            "Exact Android playtest omits actual FPS controls")
    report = read_json(one(root, "android-performance-report.json"))
    count = check_report(report, "actual Android FPS controls")
    require(report.get("platform") == "Native Android x86_64 emulator"
            and report.get("physical_galaxy_a35_test") is False and report.get("performance_claim") is None,
            "Android FPS UI evidence is being misrepresented as physical A35 performance")
    require_gate_marker(one(root, "android-performance.log"), "OROM_ANDROID_PERFORMANCE_OK")
    snapshots = []
    for name, enabled, cap in (("fps-baseline", False, 30), ("fps-on", True, 30),
                               ("fps-cap-60", True, 60), ("fps-cap-120", True, 120),
                               ("fps-stall", True, 120), ("fps-cap-30", True, 30),
                               ("fps-off", False, 30), ("fps-final", False, 30)):
        path = one(root, name + ".json"); sample = read_json(path)
        meter = sample.get("performance_display", {})
        require(meter.get("enabled") is enabled and meter.get("label_visible") is enabled
                and meter.get("frame_cap") == cap and meter.get("presentation_timing") is False
                and meter.get("timing_source") == "monotonic_rendering_server_frame_post_draw",
                "Android FPS snapshot differs from actual requested UI state: " + name)
        position = meter.get("label_position", [])
        require(isinstance(position, list) and len(position) == 2
                and all(isinstance(value, (int, float)) and math.isfinite(value) for value in position)
                and 0 <= position[0] < 160 and 0 <= position[1] < 120, "Android FPS label lacks a safe upper-left placement")
        if enabled:
            samples, span, fps = meter.get("window_intervals"), meter.get("window_ms"), meter.get("fps")
            require(meter.get("warming") is False and finite_positive(samples) and samples == int(samples) and 1 <= samples <= 240
                    and finite_positive(span) and finite_positive(fps)
                    and math.isclose(fps, samples * 1000 / span, rel_tol=1e-6, abs_tol=1e-6)
                    and str(meter.get("label_text", "")).startswith("FPS: ") and "…" not in meter["label_text"],
                    "Android meter substitutes a cap or omits actual rendered intervals: " + name)
            inspect_display_measurement(meter, meter["label_text"])
        snapshots.append({"name": name, "sha256": digest(path), "meter": meter})
    stall = report.get("stall", {})
    require(stall.get("requested_seconds") == .4 and finite_positive(stall.get("host_elapsed_seconds"))
            and stall["host_elapsed_seconds"] >= .4 and stall.get("not_device_performance") is True,
            "Actual Android intentional-stall observation is missing")
    before = read_json(one(root, "fps-before-stall.json")).get("performance_display", {})
    baseline = stall.get("baseline_observed_index")
    require(baseline == before.get("observed_intervals") and finite_positive(baseline) and baseline == int(baseline),
            "Android stall baseline does not match its actual pre-pause sample")
    slow_meter = next(row["meter"] for row in snapshots if row["name"] == "fps-stall")
    rows = slow_meter.get("recent_slow_frames")
    require(isinstance(rows, list) and 1 <= len(rows) <= 8, "Actual bounded slow-frame observations are absent")
    previous = -1
    for row in rows:
        index = row.get("observed_index"); interval = row.get("interval_ms")
        require(finite_positive(index) and index == int(index) and previous < index <= slow_meter["observed_intervals"]
                and finite_positive(interval) and interval >= 250
                and finite_positive(row.get("timestamp_usec"))
                and isinstance(row.get("draw_index"), (int, float)) and not isinstance(row["draw_index"], bool)
                and math.isfinite(row["draw_index"]) and row["draw_index"] >= 0 and row["draw_index"] == int(row["draw_index"]),
                "Actual slow-frame observations are malformed or reordered")
        previous = index
    actual = stall.get("observed_interval")
    require(isinstance(actual, dict) and actual in rows and actual["observed_index"] > baseline
            and actual["interval_ms"] >= 399, "Android pause lacks an actual post-baseline slow render interval")
    media = {}
    from PIL import Image
    for label in ("fps-on", "fps-cap120", "fps-stall", "fps-off"):
        path = one(root, label + ".png")
        with Image.open(path) as image:
            image.load(); require(image.width >= 640 and image.height >= 360, "Android FPS screenshot is incomplete")
            media[path.name] = {"sha256": digest(path), "dimensions": list(image.size), "bytes": path.stat().st_size}
    return {"checks": count, "snapshots": snapshots, "media": media,
            "scope": "Actual disposable Android emulator touch UI and deliberate stall; ordinary cold persistence and shipping benchmark are independently required."}


def inspect_offline_soak(repo, commit, root):
    proof = read_json(one(root, "source-proof.json"))
    native_path = one(root, "session-soak.json"); native = read_json(native_path)
    log_path = one(root, "engine.log"); raw = log_path.read_text()
    observations_path = one(root, "observations.jsonl")
    observations = [json.loads(line) for line in observations_path.read_text().splitlines()]
    heartbeats_path = one(root, "process-heartbeats.jsonl")
    heartbeats = [json.loads(line) for line in heartbeats_path.read_text().splitlines()]
    require(proof.get("source_commit") == commit and native.get("source_commit") == commit
            and proof.get("passed") is True and proof.get("source_stable") is True and proof.get("engine_stable") is True
            and proof.get("observer_errors") == [] and proof.get("physical_android") is False,
            "Offline day is incomplete, failed or belongs to another source")
    require(proof.get("engine_sha256_before") == PROFILE_ENGINE_SHA256 == proof.get("engine_sha256_after")
            and proof.get("required_duration_seconds") == 1440 and proof.get("process_deadline_seconds") == 1590,
            "Offline day engine or full-duration contract differs")
    for path, field in (("tools/run_session_soak.py", "python_harness_sha256"), ("qa/session_soak.gd", "native_harness_sha256")):
        require(hashlib.sha256(git(repo, "show", f"{commit}:{path}")).hexdigest() == proof.get(field),
                "Offline day used another observer: " + path)
    require(digest(native_path) == proof.get("native_report_sha256") and digest(log_path) == proof.get("raw_log_sha256")
            and digest(observations_path) == proof.get("observations_sha256")
            and digest(heartbeats_path) == proof.get("process_heartbeats_sha256"), "Offline raw evidence hash mismatch")
    before = read_json(one(root, "source-before.json")); after = read_json(one(root, "source-after.json"))
    require(before == after and before.get("source_commit") == commit
            and set(before.get("tracked", {})) == set(source_tree(repo, commit)), "Offline day source inventory changed or is incomplete")
    source_proof = verify_source_hashes(repo, commit, before["tracked"], "complete offline day")
    profile_file_inventory(before.get("prepared_assets"), "offline prepared raw assets", assets=True)
    helper = source_module(repo, commit, "tools/run_session_soak.py")
    errors = helper.acceptance_errors(native, raw, proof.get("process_exit_code"), True, True, heartbeats, "")
    require(not errors, "Offline lifetime observation failed independent checks: " + str(errors))
    # The day observer deliberately accumulates keyed invariant failures;
    # other native fixtures use a list. Keep that real schema, without making
    # the generic report checker silently accept arbitrary non-list failures.
    require(type(native.get("failures")) is dict and not native["failures"],
            "Offline day records invariant failures or omits their real schema")
    native_checks = {key: value for key, value in native.items() if key != "failures"}
    require(check_report(native_checks, "complete offline day") > 0 and native.get("display") == "headless"
            and native.get("audio_driver") == "Dummy", "Offline lifetime scope is misrepresented")
    require(len(heartbeats) == proof.get("observed_heartbeats") and heartbeats,
            "Offline process heartbeat count differs from the receipt")
    require([row.get("minute") for row in observations] == list(range(25))
            and all(not row.get("invariant_failures") for row in observations)
            and observations[0] == native.get("first") and observations[-1] == native.get("last"),
            "Offline day omits actual minute observations or disagrees with final report")
    normal_modes = {"inspection": False, "smoke_test": False, "android_test": False,
                    "time_scale": 1.0, "max_fps": 30, "frame_sampling_active": True,
                    "soundscape_enabled": True, "guest_saving_enabled": True,
                    "household_saving_enabled": True, "world_saving_enabled": True}
    require(all(isinstance(row.get("runtime_mode"), dict)
                and all(row["runtime_mode"].get(key) == value for key, value in normal_modes.items())
                for row in observations), "Offline observations do not retain ordinary audio, AI saves, time and frame cap")
    last = observations[-1]
    require(finite_positive(last.get("elapsed_seconds")) and last["elapsed_seconds"] >= 1440
            and abs(last.get("clock_delta_seconds", 0) - last["elapsed_seconds"]) < .5
            and last.get("persistence", {}).get("checksum_valid") is True and last["persistence"].get("saves", 0) > 0,
            "Offline day lacks real clock advance and a valid ordinary autosave")
    saved = last["persistence"]
    candidates = [path for name in ("OROM-world-v2.save", "OROM-world-v2.save.bak")
                  for path in root.rglob(name) if path.is_file() and not path.is_symlink()]
    # Teardown can cross one normal autosave boundary. The exact last observed
    # file must therefore survive as the current save or its ordinary backup.
    matching = [path for path in candidates if path.stat().st_size == saved.get("bytes")
                and digest(path) == saved.get("sha256")]
    require(matching, "Actual last ordinary autosave bytes are absent from main/backup evidence")
    payload = matching[0].read_bytes(); magic = b"OROMWORLD2"; header = len(magic) + 36
    require(payload.startswith(magic) and header <= len(payload) <= header + 2097152,
            "Offline autosave has an invalid real envelope")
    length = int.from_bytes(payload[len(magic):len(magic) + 4], "little")
    require(length == len(payload) - header
            and hashlib.sha256(payload[header:]).digest() == payload[len(magic) + 4:header],
            "Offline autosave's actual payload checksum or length is invalid")
    progress = [json.loads(line.split(" ", 1)[1]) for line in raw.splitlines() if line.startswith("OROM_SOAK_PROGRESS ")]
    require(len(progress) == 25 and all(row.get("minute") == obs["minute"] and row.get("elapsed_seconds") == obs["elapsed_seconds"]
                                      for row, obs in zip(progress, observations)), "Offline raw progress differs from durable snapshots")
    require_gate_marker(log_path, "OROM_SESSION_SOAK_OK")
    require_gate_marker(one(root, "session-soak.log"), "OROM_OFFLINE_SOAK_OK")
    return {"passed": True, "source_commit": commit, "real_seconds": last["elapsed_seconds"],
            "clock_seconds": last["clock_delta_seconds"], "ordinary_autosaves": last["persistence"]["saves"],
            "minute_snapshots": len(observations), "process_heartbeats": len(heartbeats), "source_proof": source_proof,
            "ordinary_save": {"artifact_path": matching[0].relative_to(root).as_posix(),
                              "sha256": saved["sha256"], "bytes": len(payload), "payload_checksum_verified": True},
            "native_checks": len(native["checks"]), "metrics": native.get("metric_extrema"),
            "scope": "Complete ordinary idle offline day, headless Dummy audio with sampled owned-socket absence; no rendered/physical Android FPS, acoustic or thermal acceptance."}


def inspect(args):
    require(re.fullmatch(r"[0-9a-f]{40}", args.commit), "--commit must be the full lowercase Git SHA")
    require(args.run > 0 and re.fullmatch(r"[0-9a-f]{64}", args.expected_certificate_sha256), "Invalid run or expected signer")
    require(git(args.repo, "rev-parse", args.commit + "^{commit}").decode().strip() == args.commit, "Commit absent from explicit repository")
    proof_path = args.acceptance or args.ci / "verified-run.json"; accepted = read_json(proof_path)
    require(accepted.get("source_commit") == args.commit and accepted.get("id") == args.run and accepted.get("status") == "completed" and accepted.get("conclusion") == "success" and accepted.get("raw_runtime_logs_accepted") is True, "Missing completed exact-source/run acceptance")
    index = read_json(args.artifact_index) if args.artifact_index else None
    receipts, archives = {}, {}
    for name in ARTIFACTS:
        receipt = read_json(args.ci / (name + "-receipt.json")); artifact_identity(receipt, name, args.commit, args.run, index)
        proof = inspect_archive(args.ci / (name + ".zip"), args.ci / name)
        require(receipt.get("downloaded_zip_sha256") == proof["sha256"] and receipt.get("downloaded_zip_bytes") == proof["bytes"] and receipt.get("digest") == "sha256:" + proof["sha256"], f"Artifact download identity mismatch: {name}")
        if "size_in_bytes" in receipt:
            require(receipt["size_in_bytes"] == proof["bytes"], f"Provider artifact length mismatch: {name}")
        require(receipt.get("files") == len(proof["members"]), f"Artifact member count mismatch: {name}")
        receipts[name], archives[name] = receipt, proof
    arm, native, android, product, soak = (args.ci / n for n in ARTIFACTS)
    required_gates = inspect_required_gates(args.repo, args.commit, native, product, soak)
    offline_soak = inspect_offline_soak(args.repo, args.commit, soak)
    for root in (arm, product):
        require(one(root, "SOURCE_COMMIT").read_text().strip() == args.commit, f"Embedded source mismatch: {root}")
        require(read_json(one(root, "build_info.json")).get("source_commit") == args.commit, f"Build-info source mismatch: {root}")
    checker = source_module(args.repo, args.commit, "tools/check_apk.py")
    apk = one(arm, "orom-debug.apk"); apk_proof = checker.inspect_apk(apk, require_notices=True, source_commit=args.commit)
    quality_checker = source_module(args.repo, args.commit, "tools/asset_bundle_checks.py")
    quality_assets = quality_checker.inspect_quality_assets(apk, require_fauna=True)
    require(read_json(one(arm, "quality-assets-apk.json")) == quality_assets,
            "CI quality-asset receipt differs from real packaged resources")
    apk_proof["quality_assets"] = quality_assets
    require(len(apk_proof["packaged_license_notices"]) == len(checker.NOTICE_REQUIREMENTS), "Packaged notices differ from exact-source requirements")
    require(read_json(one(arm, "apk.json")).get("sha256") == apk_proof["sha256"], "CI APK report hash mismatch")
    sums = one(arm, "SHA256SUMS").read_text().split()
    require(len(sums) == 2 and sums[0] == apk_proof["sha256"] and Path(sums[1]).name == apk.name, "APK SHA256SUMS mismatch")
    permission_checker = source_module(args.repo, args.commit, "tools/check_android_permissions.py")
    permissions = permission_checker.inspect_permissions(one(arm, "permissions.txt").read_text(), lan=True, microphone=True)
    require(permissions.get("permissions") == read_json(one(arm, "permission-check.json")).get("permissions"), "CI manifest permission evidence disagrees")
    package = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", one(arm, "badging.txt").read_text())
    require(package is not None and package[1] == "com.orom.stillwaters" and package[3] == apk_proof["packaged_build_info"]["version"], "APK package/version provenance mismatch")
    version_code_proof = verify_apk_version_code(args.repo, args.commit, package[2])
    signature = verify_signature(apk, args.apksig_jar, args.apksig_sha256, args.expected_certificate_sha256, one(arm, "signature.txt"))
    native_reports = []
    for path in sorted(native.rglob("*.json")):
        report = read_json(path)
        if isinstance(report, dict) and "checks" in report:
            native_reports.append({"report": str(path.relative_to(native)), "checks": check_report(report, str(path))})
    require(native_reports, "No native gate reports")
    input_report = read_json(one(android, "android-input-report.json")); phone_report = read_json(one(android, "android-phone-report.json"))
    input_checks = check_report(input_report, "android-input-report.json"); phone_checks = check_report(phone_report, "android-phone-report.json")
    android_performance = inspect_android_performance(args.repo, args.commit, android)
    voice = inspect_voice(read_json(one(android, "android-voice-report.json")))
    emulator = read_json(one(android, "emulator-apk.json"))
    require(emulator.get("abi") == "x86_64" and emulator.get("packaged_build_info", {}).get("source_commit") == args.commit and emulator.get("android_test_argument_required") is True, "Wrong-source/non-QA Android emulator export")
    photo = phone_report.get("photograph", {}); path = one(android, "phone-captured-world.jpg")
    require(digest(path) == photo.get("sha256") and path.stat().st_size == photo.get("bytes"), "Actual Android photo hash mismatch")
    from PIL import Image
    with Image.open(path) as image:
        image.load(); require(image.size == (photo.get("width"), photo.get("height")), "Android photo dimensions mismatch")
    logs = {name: scan_logs(args.ci / name) for name in ARTIFACTS[1:]}
    logs["accepted_workflow"] = scan_logs(args.ci / "workflow-job.log", workflow=True)
    movie_report = read_json(one(product, "gameplay.json")); check_report(movie_report, "gameplay.json")
    media = read_json(one(product, "gameplay-media.json"))
    require(movie_report.get("build_info", {}).get("source_commit") == args.commit and media.get("source_commit") == args.commit, "Native movie belongs to another source")
    movie = one(product, Path(media["output"]["file"]).name); movie_proof = inspect_movie(movie, media)
    require(0 <= movie_proof["video_frames"] - movie_report.get("frames", -999) <= 1, "Movie frame count differs from actual scene report")
    movie_proof["motion_route"] = inspect_movie_motion(movie_report, product)
    profile = read_json(one(product, "profile.json")); profile_valid(profile, args.commit, "CI native profile")
    local_profiles, profile_files = inspect_local_profiles(args)
    return {"source_commit": args.commit, "source_tree": git(args.repo, "rev-parse", args.commit + "^{tree}").decode().strip(), "run_id": args.run, "run_url": f"https://github.com/Khayom1/orom-game/actions/runs/{args.run}", "accepted_run": accepted,
            "package": {"name": package[1], "version_code": int(package[2]), "version": package[3]}, "version_code_proof": version_code_proof, "apk": apk_proof, "signature": signature, "permissions_from_verified_CI_aapt2_dump": permissions,
            "packaged_notice_count": len(apk_proof["packaged_license_notices"]), "receipts": receipts, "artifact_archive_proof": archives, "native_gate_reports": native_reports, "required_gate_proof": required_gates,
            "android": {"platform": "Android x86_64 emulator; delivered ABI separately verified ARM64", "input_checks": input_checks, "phone_checks": phone_checks, "performance_controls": android_performance, "voice": voice, "actual_photo": photo, "physical_Galaxy_A35_tested": False},
            "raw_log_checks": logs, "offline_soak": offline_soak, "native_movie": movie_proof, "phone_media": inspect_phone_media(native), "ci_profile": profile, "local_profile_comparison": local_profiles, "visual_inspection": inspect_visual_receipt(args.ci, args.commit, args.run),
            "_apk_path": apk, "_movie_path": movie, "_profile_files": profile_files, "_acceptance_path": proof_path}


def public_proof(proof):
    return {key: value for key, value in proof.items() if not key.startswith("_")}


def zip_tree(root, target):
    with ZipFile(target, "w", ZIP_DEFLATED, compresslevel=6) as bundle:
        for path in sorted(root.rglob("*")):
            if path.is_file():
                bundle.write(path, str(path.relative_to(root)))
    with ZipFile(target) as bundle:
        require(bundle.testzip() is None, f"Output ZIP CRC failure: {target}")


def make_source_zip(repo, commit, path):
    prefix = "orom-game-" + commit[:12] + "/"
    git(repo, "archive", "--format=zip", "--prefix=" + prefix, "--output=" + str(path), commit)
    proof = inspect_archive(path)
    with ZipFile(path) as bundle:
        require(bundle.comment.decode() == commit, "Source ZIP lacks exact Git commit comment")
    proof.update({"source_commit": commit, "source_tree": git(repo, "rev-parse", commit + "^{tree}").decode().strip(), "scope": "Exact committed source; ignored CI-prepared assets are rebuilt by pinned workflow. Separate source ZIP must not be uploaded to Library."})
    return proof


def source_links(repo, commit, tree):
    links = {}
    for entry in git(repo, "ls-tree", "-rz", "--full-tree", commit).split(b"\0"):
        if not entry:
            continue
        metadata, raw_name = entry.split(b"\t", 1); name = raw_name.decode()
        if name in ("README.md", "THIRD_PARTY_NOTICES.md", "LICENSE", "LICENSE.md") or name.startswith("docs/") and name.endswith(".md"):
            links[name] = {"git_blob": metadata.decode().split()[2], "url": f"https://github.com/Khayom1/orom-game/blob/{commit}/{name}"}
    return {"source_commit": commit, "source_tree": tree, "source_archive_url": f"https://github.com/Khayom1/orom-game/archive/{commit}.zip", "files": links, "storage_scope": "Repository files are linked, not embedded; the separate local source archive is excluded from Library evidence."}


def guide_tajik(proof, apk_name, source_name, movie_name):
    package, apk, android = proof["package"], proof["apk"], proof["android"]
    scenarios = ", ".join(row["scenario"] for row in proof["ci_profile"]["samples"])
    commit = proof["source_commit"]
    return f'''# OROM {package["version"]} — насб ва шарҳи далелҳо

## Манбаи ҳамин баста

- Commit: `{commit}`; Git tree: `{proof["source_tree"]}`.
- [GitHub Actions-и қабулшуда]({proof["run_url"]}).
- APK: `{apk_name}`; ABI: **ARM64-v8a**; package: `{package["name"]}`; versionCode: **{package["version_code"]}**.
- SHA-256-и APK: `{apk["sha256"]}`.
- SHA-256-и шаҳодатномаи имзо: `{proof["signature"]["signers"][0]["sha256"]}`.
- Аз худи APK **{proof["packaged_notice_count"]}** ҳуҷҷати зарурии иҷозатнома аз рӯйи талаботи ҳамин commit хонда ва санҷида шуд.

Ин APK-и development-и имзошуда аст. Калиди production эҷод ё ба баста гузошта нашудааст. Калиди хусусӣ ва keystore дохил нестанд.

## Насб ва навсозӣ

1. Файли APK-ро ба телефони Android-и ARM64 гузаронед ва hash-ро бо `SHA256SUMS.txt` муқоиса кунед.
2. Файлро аз My Files ё download-и худ кушоед. Агар Android иҷозати насб аз ҳамин манбаъро пурсад, онро барои барномаи кушояндаи APK диҳед ва баъд аз насб боз хомӯш кунед.
3. APK-и расмии 0.2 аз run `49384814653` имзои дигар дорад ва ба ҳамин APK **бевосита навсозӣ намешавад**. Имзои санҷидашудаи он `bc6763b04e3c13a4035d15b427f55ea3dbbb690cd22837fa792f3fc96c314562` аст; имзои баста дар боло нишон дода шудааст. То мавҷуд будани нусхаи эҳтиётии санҷидашуда насби пешинаро нигоҳ доред ва маълумоти онро пок накунед. Ҳазфи барнома метавонад ҷаҳон ва Gallery-ро нобуд кунад; муваффақияти backup ё барқароркунӣ дар телефони шумо санҷида нашудааст. Навсозиҳои 0.5 бо калиди development-и қабулшуда метавонанд дар ҷой насб шаванд, агар versionCode ҳам мувофиқ бошад. [Дастури гузариш аз 0.2](https://github.com/Khayom1/orom-game/blob/{commit}/docs/ANDROID_UPGRADE_05.md)-ро хонед.
4. Бозии якнафара интернет, ҳисоби беруна ё пардохт талаб намекунад. Balanced ҳадафи 30 FPS дорад; устувории он дар Galaxy A35-и ҷисмонӣ ҳанӯз чен нашудааст.

Manifest танҳо INTERNET барои socket-и LAN ва RECORD_AUDIO барои занги интихобкардаи бозигарро талаб мекунад. Дар оғози офлайн микрофон фаъол намешавад; иҷозат ҳангоми оғози воқеии занг пурсида мешавад.

## Идоракунӣ ва смартфон

Ҷойстик ҳангоми ламс дар чоряки чапи поён пайдо мешавад. Кашиши кам қадами ором ва кашиши пурра давидан медиҳад; ангушти дигар камераро идора мекунад. Амалҳои гирифтан, нишастан, дар, мошин ва суҳбат аз вазъият пайдо мешаванд. Пахши кӯтоҳи дари мошин ба курсӣ менишонад; нигоҳ доштан танҳо дарро мекушояд ё мебандад.

Телефонро аз иконкаи худ бароред. Камера байни намуди якум, сеюм ва Phone Focus мегузарад; расидани даст ба телефон бояд анҷом ёбад. Дар Phone Focus ба экрани 3D ламс кунед. Home/Back бармегардонад; Gallery аксҳои воқеии гирифташударо нигоҳ медорад. Харита дар телефон аст. Companion миқдори нони худи бозигар ва амали захираи ҷаҳонро нишон медиҳад.

## LAN ва занг

Дӯстон ба як Wi-Fi ё Hotspot-и маҳаллӣ пайваст мешаванд. Дар танзимоти телефони дохили бозӣ як нафар Host мекунад; дигарон IP-и маҳаллии нишон додашударо ворид намуда Join мекунанд. Занг ва паём танҳо ба тамоси дохилии ҳамон сессия меравад. Мубодилаи ҷойгиршавӣ ихтиёрӣ аст. Пас аз қатъи пайвастшавӣ ҷаҳони шахсӣ барқарор мешавад; далели рафтори дақиқ ва маҳдудиятҳо дар ҳуҷҷатҳои ҳамин commit ҳастанд.

## FPS ва санҷиш дар телефони худ

Дар Танзимот «Нишон додани FPS»-ро фаъол кунед. Нишондиҳандаи кунҷи чапи боло суръати воқеии frame-ҳои муҳаррикро аз соати monotonic ҳисоб мекунад; он аз diagnostics ва интихоби ҳадди 30/60/120 FPS мустақил аст. Танзимот баъди бозоғозӣ нигоҳ дошта мешавад. Ҳадди 120 FPS иҷозати бештар рендер кардан медиҳад, вале натиҷаи воқеии 120 FPS ё timing-и пешниҳоди frame ба дисплейро кафолат намедиҳад.

Барои ченкунӣ дар қисми санҷиши дастгоҳ сенария ва давомнокии 30/60/120/300 сонияро интихоб карда, сабтро оғоз кунед. Меню баста мешавад; дар давоми сабт худатон роҳ гардед, давед, шино кунед, мошин ронед ё телефонро истифода баред. Номи сенария аз интихоб меояд ва худ аз худ исбот намекунад, ки ҳамаи ин амалҳо иҷро шуданд. AI, садо, autosave ва адаптатсияи одии сифат фаъол мемонанд. Барои муқоисаи одилона дар ҳар ду версия ҳамон масир, ҳаво ва танзимотро истифода баред. Тағйири resolution ё танзимот дар report сабт мешавад.

Ҳисоботи маҳаллӣ frame interval-ҳои воқеӣ, миёнаи FPS, p50/p95/p99, p99-equivalent FPS, frame-ҳои суст, хотираи дастрас ба муҳаррик ва commit-ро нигоҳ медорад. Вақти меню алоҳида аст. «Нусха»-и хулосаро метавонед барои баррасӣ фиристед; ба сервер худкор чизе намеравад. Гармшавӣ, масрафи батарея ва ҳисси бароҳатии бозиро алоҳида қайд кунед: ҳисобот ченкунии сохтаи ин нишондиҳандаҳоро надорад. [Дастури муфассали санҷиши A35](https://github.com/Khayom1/orom-game/blob/{commit}/docs/PERFORMANCE_DEVICE_05.md).

## Кадом далел чӣ маъно дорад

| Далел | Маҳдудияти даъво |
|---|---|
| APK-и ARM64 | ABI, hash, имзои cryptographic ва манбаи дохили файл санҷида шудаанд; насб дар A35-и ҷисмонӣ анҷом нашудааст. |
| Android x86_64 | {android["input_checks"]} санҷиши input, {android["phone_checks"]} санҷиши телефон ва {android["voice"]["checks"]} санҷиши занг; ду capture-и воқеии микрофони emulator бо {android["voice"]["received_packets"]} бастаи PCM ба қабулкунанда расиданд. Ин санҷиши сифати акустикии ду телефони ҷисмонӣ нест. |
| FPS ва танзимот | Ламси Android барои ON/OFF, 30/60/120 ва таваққуфи қасдии frame санҷида шудааст; нигоҳдории танзимот дар се оғози ҷудогонаи бозии native низ санҷида шуд. Инҳо далели 30 ё 120 FPS дар A35 нестанд. |
| Benchmark-и муқаррарӣ | Ду сабти воқеӣ тавассути интерфейс: қатъи интихобии корбар ва анҷоми автоматии 30 сония. Садо, AI ва autosave-и муқаррарӣ фаъоланд; рақамҳои software renderer ба телефон нисбат дода намешаванд. |
| Давраи пурраи офлайн | 1440 сонияи воқеии фаъол бо 25 мушоҳидаи дақиқаӣ, ҳолати NPC/ҷаҳон ва сабти checksum-санҷидашуда. Санҷиши socket-ҳои раванди бозӣ фосилавӣ аст; набудани socket дар sample далели packet capture нест. Ин санҷиши устувории native аст, на санҷиши гармшавии телефон. |
| `{movie_name}` | Видеои муҳаррики native бо садои воқеии муҳаррик; {proof["native_movie"]["video_frames"]} frame, {proof["native_movie"]["duration_seconds"]:.3f} сония. |
| Camera-и телефон | JPEG ва AVI-и воқеии дохили ҷаҳон; AVI **бе аудио** аст ва аз видеои gameplay ҷудо нигоҳ дошта шудааст. |
| Profiling | Саҳнаҳои {scenarios}; муҳит ва renderer дар report сабтанд. Дар реҷаи inspection autosave, садои муҳит ва садои мошин хомӯшанд; ин арзиши пурраи CPU-и бозии муқаррарӣ нест. FPS-и software renderer натиҷаи A35 нест. |
| Baseline 0.4 | Агар илова шуда бошад, дар `historical-0.4` бо commit-и ҷудогона аст. Он APK-и нав ё далели хусусиятҳои 0.5 нест. Фарқи cache/import ченаки назоратшудаи сарфаи RAM намесозад. |

`release.json`, report-ҳои хом, screenshot-ҳо, receipt-ҳои artifact, provenance ва `EVIDENCE_MANIFEST.json` пайванди манбаъро нигоҳ медоранд. `SHA256SUMS.txt` hash-и файлҳои таҳвилшударо медиҳад. Native ва Android алоҳидаанд; мавқеъ ё камераҳои махсуси санҷишӣ дар report-ҳои худ шарҳ доранд.

## Код, иҷозатномаҳо ва корҳои боқимонда

[Коди дақиқи ҳамин commit](https://github.com/Khayom1/orom-game/tree/{commit}) ва [бойгонии GitHub](https://github.com/Khayom1/orom-game/archive/{commit}.zip) манбаи коданд. Файли алоҳидаи `{source_name}` низ танҳо ҳамин commit-ро дорад; он ба evidence ZIP дохил нест. Ассетҳои тайёршавандаи CI аз workflow ва манбаъҳои hash-pinned боз сохта/гирифта мешаванд. Ҳуҷҷатҳо нусхабардорӣ нашудаанд: `SOURCE_LINKS.json` URL ва Git blob-и дақиқи онҳоро медиҳад. Иҷозатномаҳои воқеии дохили APK дар `packaged-notices` ҳастанд.

Моделҳо ва ҳаракатҳои асосии инсон Rocketbox/MIT, қисме аз сатҳҳо Poly Haven/CC0, садоҳои табиат public-domain ё CC BY 3.0 мебошанд. Геометрия ва мусиқии нави аслии OROM иҷозатномаҳои ҳуҷҷатшудаи худро доранд. 121 клипи тоҷикӣ аз як base voice-и Meta MMS-TTS-TGK омада, **CC BY-NC 4.0** мемонанд; пеш аз нашри тиҷоратӣ бояд иваз ё ҳуқуқи мувофиқ гирифта шаванд. Онҳо сабти овозҳои чанд инсони воқеӣ нестанд.

Намуди LC200/A35 ва услуби интерфейс reference мебошанд, на replica-и иҷозатдор ё Android/One UI-и воқеӣ. Истироҳати канори кат хоби дарозкашида нест. Як масири расондани бор тамоми нақлиёти худмухторро ифода намекунад. Host migration, Opus/AEC, мубодилаи LAN-и Gallery, portrait depth, сабти MP4-и дохили телефон ва ченкунии гармшавӣ/батареяи A35 ҳанӯз даъво намешаванд. [Рӯйхати талабот ва маҳдудиятҳо](https://github.com/Khayom1/orom-game/blob/{commit}/docs/OROM_REQUIREMENTS_LEDGER.md) ва handoff-и ҳамин commit-ро хонед.
'''


def copy_verified(source: Path, target: Path, expected: dict):
    require(not source.is_symlink(), f"Symlink changed during copy: {source}")
    target.parent.mkdir(parents=True, exist_ok=True); shutil.copy2(source, target)
    require(target.stat().st_size == expected["bytes"] and digest(target) == expected["sha256"], f"File changed during copying: {source}")


def assemble(args, proof):
    require(not args.output.is_symlink(), "Output must not be a symlink")
    destination = args.output.resolve()
    require(not destination.exists(), f"Output exists; refusing overwrite: {destination}")
    for root in (args.ci, args.repo, args.baseline_dir, args.local_profile_dir):
        if root is not None:
            require(not destination.is_relative_to(root.resolve()), f"Output must be outside immutable inputs: {root}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    stem = f"OROM-{proof['package']['version']}-{args.commit[:12]}"
    require(re.fullmatch(r"[A-Za-z0-9._-]+", stem), "Unsafe version filename")
    with tempfile.TemporaryDirectory(prefix=".orom-stage-", dir=destination.parent) as directory:
        stage = Path(directory) / "delivery"; stage.mkdir()
        apk_name, movie_name, source_name = stem + "-arm64.apk", stem + "-gameplay.mp4", stem + "-source.zip"
        copy_verified(proof["_apk_path"], stage / apk_name, {"bytes": proof["_apk_path"].stat().st_size, "sha256": proof["apk"]["sha256"]})
        copy_verified(proof["_movie_path"], stage / movie_name, proof["native_movie"])
        source_proof = make_source_zip(args.repo, args.commit, stage / source_name)
        evidence = stage / "evidence"; evidence.mkdir(); excluded = []
        for name in ARTIFACTS:
            root = args.ci / name
            for path in sorted(root.rglob("*")):
                if not path.is_file():
                    continue
                relative = str(path.relative_to(root))
                if path in (proof["_apk_path"], proof["_movie_path"]) or not evidence_file_allowed(relative):
                    excluded.append({"artifact": name, "member": relative, "sha256": digest(path), "reason": "Separately delivered APK/movie, QA-only binary, or Git-backed source/docs/archive excluded from generated evidence"})
                    continue
                copy_verified(path, evidence / name / relative, proof["artifact_archive_proof"][name]["members"][relative])
            shutil.copy2(args.ci / (name + "-receipt.json"), evidence / (name + "-receipt.json"))
        shutil.copy2(proof["_acceptance_path"], evidence / "verified-run.json")
        for name in ("workflow-job.log", "workflow-job-audit.json", "visual-inspection.json", "android-independent-audit.json", "phone-media-independent-check.json"):
            path = args.ci / name
            if path.is_file():
                if path.suffix == ".json":
                    report = read_json(path)
                    if "source_commit" in report:
                        require(report["source_commit"] == args.commit, f"Stale supplemental inspection: {name}")
                    if "run_id" in report:
                        require(report["run_id"] == args.run, f"Wrong-run supplemental inspection: {name}")
                shutil.copy2(path, evidence / name)
        if args.artifact_index:
            shutil.copy2(args.artifact_index, evidence / "artifact-provider-index.json")
        with ZipFile(proof["_apk_path"]) as apk:
            for notice in proof["apk"]["packaged_license_notices"]:
                relative = archive_name(notice["resource"].removeprefix("res://"))
                path = evidence / "packaged-notices" / str(relative); path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(apk.read(notice["apk_member"]))
                require(digest(path) == notice["sha256"], "Extracted packaged notice hash differs")
        write_json(evidence / "SOURCE_LINKS.json", source_links(args.repo, args.commit, proof["source_tree"]))
        for path, relative in proof["_profile_files"]:
            require(evidence_file_allowed(relative), f"Unexpected source file in profile evidence: {path}")
            copy_verified(path, evidence / "software-profiles" / relative, {"bytes": path.stat().st_size, "sha256": digest(path)})
        images = stage / "screenshots"; images.mkdir(); selected = []
        preferred = ("gameplay-phone-home.png", "gameplay-driving-cabin.png", "gameplay-shore.png", "gameplay-village.png", "phone-selfie.png", "night.png", "rural-bogiston.png", "rural-chashmasor.png", "rural-bakery.png", "rural-phone-map.png", "rural-life-carried-flour.png", "rural-water-creek.png", "rural-fauna-drinking.png", "grip-after-phone-moving-right.png", "grip-after-stone-held.png", "coast-surface-rim-after.png", "coast-surface-coast-after.png", "gameplay-jump-airborne.png", "gameplay-swimming.png", "gameplay-water-first-person.png", "gameplay-shore-return.png")
        from PIL import Image
        for name in preferred:
            found = [path for artifact in ("orom-native-product-evidence", "orom-build-evidence") for path in (args.ci / artifact).rglob(name)]
            if not found:
                continue
            original = found[0]
            with Image.open(original) as image:
                image.verify()
            artifact = original.relative_to(args.ci).parts[0]
            member = str(original.relative_to(args.ci / artifact))
            copy_verified(original, images / name, proof["artifact_archive_proof"][artifact]["members"][member])
            selected.append({"file": "screenshots/" + name, "original": str(original.relative_to(args.ci)), "sha256": digest(original)})
        require(selected, "No source-bound screenshot candidates")
        release = public_proof(proof)
        release.update({"source_archive": source_proof, "selected_screenshots": selected, "excluded_source_duplicate_or_QA_files": excluded, "assembly_scope": "Inputs read only; cryptographic APK verification; separate exact-commit source archive; historical baseline segregated; no repository code/docs in generated evidence ZIP."})
        write_json(evidence / "release.json", release); write_json(evidence / "signature-independent.json", proof["signature"])
        write_json(evidence / "apk-independent-check.json", proof["apk"]); write_json(evidence / "native-gate-summary.json", proof["native_gate_reports"])
        guide = guide_tajik(proof, apk_name, source_name, movie_name)
        (stage / "INSTALL_AND_EVIDENCE_TG.md").write_text(guide, encoding="utf-8")
        (evidence / "INSTALL_AND_EVIDENCE_TG.md").write_text(guide, encoding="utf-8")
        (stage / "SOURCE_COMMIT").write_text(args.commit + "\n")
        manifest = {str(p.relative_to(evidence)): {"bytes": p.stat().st_size, "sha256": digest(p)} for p in sorted(evidence.rglob("*")) if p.is_file()}
        write_json(evidence / "EVIDENCE_MANIFEST.json", {"source_commit": args.commit, "run_id": args.run, "files": manifest})
        zip_tree(evidence, stage / (stem + "-evidence.zip"))
        inventory = {str(p.relative_to(stage)): {"bytes": p.stat().st_size, "sha256": digest(p)} for p in sorted(stage.rglob("*")) if p.is_file()}
        write_json(stage / "DELIVERY_MANIFEST.json", {"source_commit": args.commit, "run_id": args.run, "files": inventory, "do_not_upload_to_library": [source_name]})
        sums = [(name, info["sha256"]) for name, info in inventory.items()] + [("DELIVERY_MANIFEST.json", digest(stage / "DELIVERY_MANIFEST.json"))]
        (stage / "SHA256SUMS.txt").write_text("".join(sha + "  " + name + "\n" for name, sha in sorted(sums)))
        require(not destination.exists(), "Output appeared during validation; refusing overwrite")
        os.rename(stage, destination)
    return {"source_commit": args.commit, "run_id": args.run, "output": str(destination), "apk": str(destination / apk_name), "source_zip_do_not_upload_to_library": str(destination / source_name), "movie": str(destination / movie_name), "evidence_zip": str(destination / (stem + "-evidence.zip")), "guide": str(destination / "INSTALL_AND_EVIDENCE_TG.md"), "packaged_notice_count": proof["packaged_notice_count"], "files": len(inventory) + 2}


def parser():
    p = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    p.add_argument("--ci", type=Path, required=True, help="One downloaded accepted-run directory, never modified")
    p.add_argument("--repo", type=Path, required=True, help="Git object database containing explicit commit")
    p.add_argument("--commit", required=True); p.add_argument("--run", type=int, required=True)
    p.add_argument("--output", type=Path, help="New output outside all inputs")
    p.add_argument("--check-only", action="store_true")
    p.add_argument("--acceptance", type=Path, help="Defaults to CI/verified-run.json")
    p.add_argument("--artifact-index", type=Path, help="Required for old receipts lacking workflow_run")
    p.add_argument("--apksig-jar", type=Path, required=True); p.add_argument("--apksig-sha256", default=APKSIG_SHA256)
    p.add_argument("--expected-certificate-sha256", required=True)
    p.add_argument("--baseline-dir", type=Path, help="Optional explicit historical 0.4 profile04-engine46 directory")
    p.add_argument("--local-profile-dir", type=Path, help="Optional exact-source profile_compare output (requires --baseline-dir), or legacy profile-{commit[:7]} directory")
    return p


def main(argv=None, *, inspect_only=False):
    args = parser().parse_args(argv)
    try:
        if inspect_only:
            require(args.output is None, "The inspector is read only; use assemble_delivery.py for explicit assembly")
            args.check_only = True
        require(not (args.check_only and args.output is not None), "--check-only cannot be combined with --output")
        require(args.check_only or args.output is not None, "Choose --check-only or provide --output")
        proof = inspect(args)
        if args.check_only:
            result = {"validated": True, "validation_scope": "Exact-source technical/artifact checks; subjective review remains separately attributed", "assembly_performed": False, "source_commit": args.commit, "run_id": args.run, "apk_sha256": proof["apk"]["sha256"], "signature": proof["signature"], "packaged_notice_count": proof["packaged_notice_count"], "native_reports": len(proof["native_gate_reports"]), "required_gate_reports": len(proof["required_gate_proof"]["required_reports"]), "android": proof["android"], "visual_inspection": proof["visual_inspection"], "profile_scenarios": [r["scenario"] for r in proof["ci_profile"]["samples"]], "baseline_comparison_available": proof["local_profile_comparison"]["comparison_available"]}
        else:
            result = assemble(args, proof)
        print(json.dumps(result, ensure_ascii=False, indent=2)); return 0
    except (Refusal, OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired) as error:
        print("OROM_DELIVERY_REFUSED: " + str(error), file=sys.stderr); return 2


if __name__ == "__main__":
    raise SystemExit(main())
