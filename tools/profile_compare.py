#!/usr/bin/env python3
"""Compare a preserved 0.4 coast with a clean current commit on one renderer.

The baseline product, old evidence and shipped profiler are never edited.
Both actual engine runs use fresh external output paths and are accepted only
with unchanged source/assets/engine, matching conditions and clean native logs.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
BASELINE_COMMIT = "200f89d7a3a46e84c674d93ce3d2e8aedd45a401"
ERRORS = re.compile(r"SCRIPT ERROR|\bERROR:|ObjectDB instances leaked|resources still in use")
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE_BUILD_HASH = "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3"
PHYSICS_OBSERVED = {
    "space_state_class": "GodotPhysicsDirectSpaceState3D",
    "body_state_class": "GodotPhysicsDirectBodyState3D",
}
INSPECTION_SCOPE = {
    "inspection_mode": True,
    "excludes": ["persistence_autosave", "ambient_soundscape", "vehicle_audio"],
    "full_shipping_cpu_audio_benchmark": False,
}


def validate_physics_evidence(report: dict, engine_sha256: str) -> dict:
    """Accept a pinned implementation observed in the actual sampled world.

    DEFAULT is not normalized globally. Official 4.6.3 registers GodotPhysics3D
    as its default, and both direct-state classes must independently identify
    that backend. The generic PhysicsServer3D wrapper is not evidence.
    """
    if engine_sha256 != ENGINE_SHA256 or report.get("engine") != "4.6.3-stable (official)" or report.get("engine_build_hash") != ENGINE_BUILD_HASH:
        raise RuntimeError("Physics implementation proof requires the exact official 4.6.3 engine")
    if report.get("physics_backend_setting") not in ("DEFAULT", "GodotPhysics3D"):
        raise RuntimeError("Unsupported declared physics backend in matched profile")
    if report.get("physics_backend_observed") != PHYSICS_OBSERVED:
        raise RuntimeError("Actual sampled-world physics implementation is missing or differs")
    if report.get("physics_threaded") is not False:
        raise RuntimeError("Matched physics proof requires the observed non-threaded configuration")
    return {
        "raw_setting": report["physics_backend_setting"],
        "observed": report["physics_backend_observed"],
        "engine_build_hash": report["engine_build_hash"],
        "threaded": report["physics_threaded"],
    }


def sha256(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def tracked_snapshot(project: Path, tree: bytes) -> dict:
    result = {}
    for entry in tree.split(b"\0"):
        if not entry:
            continue
        metadata, raw_name = entry.split(b"\t", 1)
        mode, kind, blob = metadata.decode().split()
        name = raw_name.decode()
        if kind != "blob" or mode == "120000":
            raise RuntimeError("Unsupported source tree entry: " + name)
        data = (project / name).read_bytes()
        actual = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if actual != blob:
            raise RuntimeError("Tracked source differs from its exact commit: " + name)
        result[name] = {"blob": blob, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}
    return result


def asset_snapshot(project: Path) -> dict:
    return {
        str(path.relative_to(project)): {"bytes": path.stat().st_size, "sha256": sha256(path)}
        for path in sorted((project / "assets").rglob("*")) if path.is_file()
    }


def measurement_code(source: str) -> str:
    """Output filenames may differ; all measured operations must match."""
    try:
        return source.split("func sample(title: String) -> void:", 1)[1].split(
            "func _run()", 1
        )[0].split("root.get_texture().get_image().save_png(", 1)[0]
    except IndexError as exc:
        raise RuntimeError("Profiler no longer has the expected coast sampler") from exc


def external_harness(source: str, output: Path, label: str, commit: str) -> str:
    """Redirect only output paths and add observed backend/source metadata."""
    original_measurement = measurement_code(source)
    image_prefix = json.dumps((output / (label + "-")).as_posix())
    report_path = json.dumps((output / (label + ".json")).as_posix())
    source, count = re.subn(
        r'root\.get_texture\(\)\.get_image\(\)\.save_png\("[^"]*"\s*\+\s*title\s*\+\s*"\.png"\)',
        lambda _: 'root.get_texture().get_image().save_png(' + image_prefix + '+title+".png")',
        source,
    )
    if count != 1:
        raise RuntimeError("Expected one profiler screenshot output, found " + str(count))
    source, count = re.subn(
        r'FileAccess\.open\("[^"]*",\s*FileAccess\.WRITE\)',
        lambda _: "FileAccess.open(" + report_path + ",FileAccess.WRITE)",
        source,
    )
    if count != 1:
        raise RuntimeError("Expected one profiler report output, found " + str(count))
    source, old_source_fields = re.subn(r'"source_commit"\s*:\s*"[0-9a-f]{40}"\s*,\s*', "", source)
    if old_source_fields > 1 or source.count("var result:={") != 1:
        raise RuntimeError("Unexpected profiler report schema")
    metadata = (
        '"source_commit":' + json.dumps(commit) + ','
        '"engine_build_hash":Engine.get_version_info().hash,'
        '"physics_backend_setting":ProjectSettings.get_setting("physics/3d/physics_engine","unspecified"),'
        '"physics_backend_observed":{"space_state_class":game.get_world_3d().direct_space_state.get_class(),'
        '"body_state_class":PhysicsServer3D.body_get_direct_state(game.player.get_rid()).get_class()},'
        '"physics_threaded":ProjectSettings.get_setting("physics/3d/run_on_separate_thread",false),'
        '"physics_ticks":Engine.physics_ticks_per_second,'
        '"inspection_scope":{"inspection_mode":game.inspection,'
        '"excludes":["persistence_autosave","ambient_soundscape","vehicle_audio"],'
        '"full_shipping_cpu_audio_benchmark":false},'
    )
    source = source.replace("var result:={", "var result:={" + metadata, 1)
    marker = '\tprint("OROM_PROFILE_OK ",label)'
    if source.count(marker) != 1:
        raise RuntimeError("Expected one native profile completion marker")
    source = source.replace(marker,
        '\tprint("OROM_PROFILE_PHYSICS ",JSON.stringify({"raw_setting":result.physics_backend_setting,'
        '"observed":result.physics_backend_observed,"engine_build_hash":result.engine_build_hash,'
        '"threaded":result.physics_threaded}))\n' + marker, 1)
    if measurement_code(source) != original_measurement:
        raise RuntimeError("External harness changed the measured operations")
    return source


def native_backend_files() -> dict:
    """Fingerprint an explicit private ICD and library when one is selected."""
    result = {}
    for name in os.environ.get("VK_ICD_FILENAMES", "").split(os.pathsep):
        if not name:
            continue
        path = Path(name).resolve()
        result[str(path)] = sha256(path)
        library = Path(json.loads(path.read_text())["ICD"]["library_path"])
        if not library.is_absolute():
            library = path.parent / library
        if library.is_file():
            result[str(library.resolve())] = sha256(library)
    return result


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def run_profile(project: Path, harness: Path, label: str, output: Path,
                engine: str, renderer: str, timeout: int) -> dict:
    # The existing wrapper owns Xorg startup and official engine integrity.
    # A fresh Python/Godot process per scenario prevents shared engine state.
    wrapper = output / (label + "-runner.py")
    wrapper.write_text(
        "import importlib.util,sys\nfrom pathlib import Path\n"
        "spec=importlib.util.spec_from_file_location('runner'," + repr(str(ROOT / "tools/local_render.py")) + ")\n"
        "module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)\n"
        "module.ROOT=Path(" + repr(str(project)) + ")\n"
        "sys.argv=['runner','--script'," + repr(str(harness)) + ",'--'," + repr(label) + "]\n"
        "raise SystemExit(module.main())\n", encoding="utf-8"
    )
    environment = os.environ.copy()
    environment.update(OROM_GODOT=engine, OROM_RENDER_METHOD=renderer, OROM_RENDER_TIMEOUT=str(timeout))
    log_path = output / (label + ".log")
    with log_path.open("w") as log:
        completed = subprocess.run(
            [sys.executable, str(wrapper)], env=environment, stdout=log,
            stderr=subprocess.STDOUT, timeout=timeout + 30,
        )
    text = log_path.read_text()
    if completed.returncode or "OROM_PROFILE_OK " + label not in text or ERRORS.search(text):
        raise RuntimeError("Native profile rejected; retained log: " + str(log_path))
    report = json.loads((output / (label + ".json")).read_text())
    expected_observation = validate_physics_evidence(report, sha256(Path(engine)))
    observations = [json.loads(line.split(" ", 1)[1]) for line in text.splitlines()
                    if line.startswith("OROM_PROFILE_PHYSICS ")]
    if observations != [expected_observation]:
        raise RuntimeError("Native physics observation does not match its profile report")
    if report.get("inspection_scope") != INSPECTION_SCOPE:
        raise RuntimeError("Profile omitted or changed its inspection-mode exclusions")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline-project", type=Path, required=True)
    parser.add_argument("--baseline-evidence", type=Path, required=True)
    parser.add_argument("--baseline-commit", default=BASELINE_COMMIT)
    parser.add_argument("--godot", default=os.environ.get("OROM_GODOT", "godot"))
    parser.add_argument("--renderer", choices=["mobile", "gl_compatibility"], default="mobile")
    parser.add_argument("--commit", help="Exact final current 40-hex checkout SHA")
    parser.add_argument("--output", type=Path, help="Fresh directory; existing evidence is never overwritten")
    parser.add_argument("--timeout", type=int, default=600, metavar="30..600")
    parser.add_argument("--run", action="store_true", help="Actually execute the two sequential native profiles")
    args = parser.parse_args()
    if not 30 <= args.timeout <= 600:
        parser.error("--timeout must be between 30 and 600 seconds")
    if not args.run:
        print("Prepared only. Add --run --commit <verified-final 40-hex SHA> after runtime freeze and stop other engine jobs.")
        return 0
    head = git("rev-parse", "HEAD").decode().strip()
    if args.commit != head or not re.fullmatch(r"[0-9a-f]{40}", args.commit or ""):
        raise RuntimeError("An exact final checked-out commit is required")
    if not re.fullmatch(r"[0-9a-f]{40}", args.baseline_commit):
        raise RuntimeError("Baseline commit must be a full SHA")
    if git("status", "--porcelain", "--untracked-files=all").strip():
        raise RuntimeError("Final comparison requires a clean tracked/untracked worktree; ignored prepared assets are allowed")
    baseline = args.baseline_project.resolve()
    evidence = args.baseline_evidence.resolve()
    output = (args.output or ROOT / "build" / ("profile-compare-" + head[:12] + "-" + args.renderer)).resolve()
    if output.exists():
        raise RuntimeError("Refusing to overwrite previous evidence: " + str(output))
    renderer_spec = importlib.util.spec_from_file_location("orom_local_renderer", ROOT / "tools/local_render.py")
    local_renderer = importlib.util.module_from_spec(renderer_spec)
    renderer_spec.loader.exec_module(local_renderer)
    engine, engine_hash = local_renderer.verify_engine(args.godot)
    current_profiler = ROOT / "qa/profile_route.gd"
    old_harness = evidence / "profile04-external-harness.gd"
    old_proof = evidence / "profile04-engine46-source-proof.json"
    original_current = current_profiler.read_text()
    original_baseline = old_harness.read_text()
    if measurement_code(original_current) != measurement_code(original_baseline):
        raise RuntimeError("Baseline/current coast measurement functions differ")
    current_tree = git("ls-tree", "-rz", "--full-tree", head)
    baseline_tree = git("ls-tree", "-rz", "--full-tree", args.baseline_commit)
    baseline_assets = asset_snapshot(baseline)
    historical = json.loads(old_proof.read_text())
    if historical.get("source_commit") != args.baseline_commit:
        raise RuntimeError("Baseline evidence records another commit")
    if baseline_assets != historical.get("all_asset_files_after"):
        raise RuntimeError("Baseline raw assets/import settings differ from the preserved proof")
    proof = {
        "scope": "Exact tracked 0.4/current source, same coast sampler/settings, software shared-host inspection rendering samples. Autosave, ambient soundscape and vehicle audio are excluded; not a full shipping CPU/audio benchmark. No A35, battery, thermal or causal speedup claim.",
        "baseline_commit": args.baseline_commit, "current_commit": head,
        "engine_sha256_before": engine_hash, "renderer": args.renderer,
        "baseline_source_before": tracked_snapshot(baseline, baseline_tree),
        "current_source_before": tracked_snapshot(ROOT, current_tree),
        "baseline_assets_before": baseline_assets, "current_assets_before": asset_snapshot(ROOT),
        "backend_files_before": native_backend_files(),
        "source_profiler_sha256": sha256(current_profiler),
        "historical_baseline_proof_sha256": sha256(old_proof),
        "historical_baseline_harness_sha256": sha256(old_harness),
        "baseline_asset_provenance": "Preserved raw outputs from verified 937 prepared archive; original 230 tracked 0.4 blobs retained. Not a historical 0.4 APK/import-cache byte reconstruction.",
        "import_cache_policy": "Reuse isolated 4.6.3 resources. No importer or raw baseline asset overwrite. All raw inputs/import settings, including HDR, hashed before/after.",
    }
    output.mkdir(parents=True)
    baseline_harness = output / "baseline04-harness.gd"
    current_harness = output / "current-harness.gd"
    baseline_harness.write_text(external_harness(original_baseline, output, "baseline04", args.baseline_commit))
    current_harness.write_text(external_harness(original_current, output, "current", head))
    proof["baseline_harness_sha256"] = sha256(baseline_harness)
    proof["current_harness_sha256"] = sha256(current_harness)
    write_json(output / "before.json", proof)
    old = run_profile(baseline, baseline_harness, "baseline04", output, engine, args.renderer, args.timeout)
    new = run_profile(ROOT, current_harness, "current", output, engine, args.renderer, args.timeout)
    for key, actual in [
        ("baseline_source", tracked_snapshot(baseline, baseline_tree)),
        ("current_source", tracked_snapshot(ROOT, current_tree)),
        ("baseline_assets", asset_snapshot(baseline)), ("current_assets", asset_snapshot(ROOT)),
        ("backend_files", native_backend_files()),
    ]:
        proof[key + "_after"] = actual
        if actual != proof[key + "_before"]:
            raise RuntimeError("Source/assets/native backend changed during profiling: " + key)
    for path, expected in [
        (baseline_harness, proof["baseline_harness_sha256"]), (current_harness, proof["current_harness_sha256"]),
        (old_proof, proof["historical_baseline_proof_sha256"]), (old_harness, proof["historical_baseline_harness_sha256"]),
    ]:
        if sha256(path) != expected:
            raise RuntimeError("External harness or historical proof changed: " + str(path))
    _, proof["engine_sha256_after"] = local_renderer.verify_engine(engine)
    if proof["engine_sha256_after"] != engine_hash:
        raise RuntimeError("Engine changed during profiling")
    proof["physics_backend_evidence"] = {
        "baseline": validate_physics_evidence(old, engine_hash),
        "current": validate_physics_evidence(new, engine_hash),
        "engine_sha256": engine_hash,
        "basis": "Exact official 4.6.3 registration plus both direct-state classes observed in each sampled world; raw setting strings retained.",
    }
    for key in ["engine", "engine_build_hash", "renderer", "adapter", "resolution", "quality", "physics_backend_observed", "physics_threaded", "physics_ticks", "inspection_scope"]:
        if old[key] != new[key]:
            raise RuntimeError("Mismatched profiling condition: " + key)
    if old["source_commit"] != args.baseline_commit or new["source_commit"] != head or old["renderer"] != args.renderer:
        raise RuntimeError("Incorrect source/renderer in actual engine report")
    if old["samples"][0]["scenario"] != "coast" or new["samples"][0]["scenario"] != "coast":
        raise RuntimeError("First profile scenario is not the matched coast")
    for key in ["sample_frames", "render_scale"]:
        if old["samples"][0][key] != new["samples"][0][key]:
            raise RuntimeError("Coast sample settings differ: " + key)
    from PIL import Image
    for name in ["baseline04-coast.png", "current-coast.png"]:
        with Image.open(output / name) as image:
            if image.size != (1280, 720) or max(high - low for low, high in image.convert("RGB").getextrema()) < 20:
                raise RuntimeError("Missing, blank or incorrectly sized coast image: " + name)
    proof.update(passed=True, baseline_profile=old, current_profile=new)
    proof["outputs"] = {path.name: {"bytes": path.stat().st_size, "sha256": sha256(path)} for path in output.iterdir() if path.is_file()}
    write_json(output / "source-proof.json", proof)
    print(json.dumps({"passed": True, "output": str(output), "baseline_coast": old["samples"][0], "current_coast": new["samples"][0]}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
