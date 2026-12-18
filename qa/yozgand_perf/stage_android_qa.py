#!/usr/bin/env python3
"""Make a separate, local-only QA Android export worktree; never edit source."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil

HERE = Path(__file__).resolve().parent
BUNDLE = "__qa_private_visit"
PKG = "com.orom.privatevisit.qa"
FILES = ("visit_perf.gd", "visit_perf.tscn", "checkpoints.json")
PROJECT_CONTENT = ("assets", "game", "world", "shaders", "project.godot", "export_presets.cfg", "THIRD_PARTY_NOTICES.md")
SOURCE_PATHS = (
    "game/main.tscn", "game/yozgand/visit.gd", "game/yozgand/visit_lighting.gd",
    "game/yozgand/region_atmosphere.gd", "game/yozgand/yozgand_real.gd", "game/yozgand/yozgand_real.tscn",
    "game/yozgand/route.json", "game/yozgand/panj_civic_arrival.gd",
)

def one(text: str, key: str, value: str) -> str:
    out, n = re.subn(r"(?m)^" + re.escape(key) + r"=[^\n]*$", lambda _: key + "=" + value, text)
    if n != 1:
        raise SystemExit(f"Unexpected config: need one {key} setting, found {n}. No production override made.")
    return out

def make_configs(godot: str, preset: str) -> tuple[str, str]:
    project = one(godot, "config/name", '"OROM Private Visit QA"')
    if re.search(r"(?m)^run/main_scene=\"res://game/main\.tscn\"$", project) is None:
        raise SystemExit("Expected original OROM main scene in source.")
    project = one(project, "run/main_scene", f'"res://{BUNDLE}/visit_perf.tscn"')
    if re.findall(r"(?m)^\[preset\.(\d+)\]", preset) != ["0"] or not re.search(r'(?m)^platform="Android"$', preset):
        raise SystemExit("Expected exactly one stock Android preset; review any new presets manually.")
    original_filter = re.search(r'(?m)^exclude_filter="([^"]*)"$', preset)
    data_filter = re.search(r'(?m)^include_filter="([^"]*)"$', preset)
    if original_filter is None or "qa/*" not in original_filter.group(1).split(",") or data_filter is None:
        raise SystemExit("Expected existing stock QA exclusion and explicit data include filters.")
    qa = one(preset, "name", '"Android Private Visit QA"')
    qa = one(qa, "package/name", '"OROM Private Visit QA"')
    qa = one(qa, "package/unique_name", json.dumps(PKG))
    for permission in ("internet", "record_audio"):
        qa = one(qa, f"permissions/{permission}", "false")
    qa = one(qa, "permissions/custom_permissions", "PackedStringArray()")
    qa = one(qa, "include_filter", json.dumps(data_filter.group(1) + f",{BUNDLE}/*.json"))
    assert re.search(r"(?m)^exclude_filter=.*$", qa)[0] == original_filter[0]
    return project, qa

def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()

def stage(source: Path, target: Path) -> None:
    source, target = source.resolve(), target.resolve()
    if target == source or source in target.parents or target.exists():
        raise SystemExit("Target must be a new directory outside the source worktree.")
    project, preset = make_configs((source / "project.godot").read_text(), (source / "export_presets.cfg").read_text())
    missing = [path for path in PROJECT_CONTENT + SOURCE_PATHS if not (source / path).exists()]
    if missing:
        raise SystemExit("Source is not hydrated; missing: " + ", ".join(missing))
    receipt = {
        "schema": "orom.private_visit_stage_sources.v1",
        "source_sha256": {path: sha(source / path) for path in SOURCE_PATHS},
        "manifest_sha256": sha(HERE / "checkpoints.json"),
        "entry": f"res://{BUNDLE}/visit_perf.tscn",
        "package": PKG,
    }
    target.mkdir(parents=True)
    for path in PROJECT_CONTENT:
        if path in {"project.godot", "export_presets.cfg"}:
            continue
        src, dest = source / path, target / path
        if src.is_dir():
            shutil.copytree(src, dest)
        else:
            shutil.copy2(src, dest)
    (target / "project.godot").write_text(project)
    (target / "export_presets.cfg").write_text(preset)
    qa = target / BUNDLE
    qa.mkdir()
    for file in FILES:
        raw = (HERE / file).read_text()
        (qa / file).write_text(raw.replace("res://qa/yozgand_perf/", f"res://{BUNDLE}/"))
    assert sha(qa / "checkpoints.json") == receipt["manifest_sha256"]
    (qa / "stage_sources.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(f"Staged local-only {PKG}: {target}")

def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path, help="Existing hydrated stock OROM worktree (read only)")
    p.add_argument("target", type=Path, help="New isolated QA project; must not exist or be inside source")
    z = p.parse_args()
    stage(z.source, z.target)

if __name__ == "__main__":
    main()
