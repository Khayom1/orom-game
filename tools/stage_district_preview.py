#!/usr/bin/env python3
"""Create a separate Android sprint-preview project from the hydrated district checkout.

The checkout and its production install identity are never modified. See --help.
"""
import argparse
import json
import re
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP_ID = "com.orom.stillwaters.sprintpreview"
SCENE = "res://game/yozgand/district_main.tscn"

def stage(out, code):
    out = out.resolve()
    if out == ROOT or ROOT in out.parents or out.exists():
        raise ValueError("Choose a new directory outside the source tree")
    if not 28 <= code <= 2100000000:
        raise ValueError("Invalid preview version code")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=ROOT, text=True).strip()
    subprocess.run(["git", "diff", "--quiet", "HEAD", "--", "assets", "game", "project.godot",
                    "export_presets.cfg", "world", "addons", "shaders"], check=True, cwd=ROOT)
    subprocess.run(["python3", "tools/refresh_district_export.py", "--check"], check=True, cwd=ROOT)
    preset = (ROOT / "export_presets.cfg").read_text()
    project = (ROOT / "project.godot").read_text()
    if f'run/main_scene="{SCENE}"' not in project:
        raise ValueError("Not the district entry project")
    explicit = re.fullmatch(r'export_files=PackedStringArray\((.*)\)', next(l for l in preset.splitlines() if l.startswith("export_files=")))
    must = {Path(p.removeprefix("res://")) for p in json.loads("[" + explicit[1] + "]")}
    must.update(Path(p) for p in ("project.godot", "assets/icon.svg", "addons/webrtc_native/lib/libwebrtc_native.android.template_release.arm64.so",
           "addons/webrtc_native/lib/libwebrtc_native.linux.template_debug.x86_64.so",
           "addons/webrtc_native/lib/libwebrtc_native.linux.template_release.x86_64.so",
           "addons/webrtc_native/lib/libwebrtc_native.android.template_debug.arm64.so"))
    missing = sorted(str(p) for p in must if not (ROOT / p).is_file())
    if missing:
        raise ValueError("Missing inputs: " + ", ".join(missing))
    include = next(l.split('"')[1] for l in preset.splitlines() if l.startswith("include_filter=")).split(",")
    selected = set(must)
    for pat in include:
        selected.update(p.relative_to(ROOT) for p in ROOT.glob(pat) if p.is_file())
    # Include authored dependencies of binary scenes and external glTF images.
    # They remain subject to the original Godot export filter, not blindly packaged.
    for base in ("assets", "game", "world", "shaders"):
        for p in (ROOT / base).rglob("*"):
            if p.is_file() and p.suffix.lower() in (".png",".jpg",".jpeg",".webp",".svg",
                                                    ".gdshaderinc",".gdshader",".tres",".res"):
                selected.add(p.relative_to(ROOT))
    for p in tuple(selected):
        for suffix in (".import",".uid"):
            side = Path(str(p) + suffix)
            if (ROOT / side).is_file():
                selected.add(side)
    for p in selected:
        src = (ROOT / p).resolve()
        if not src.is_relative_to(ROOT):
            raise ValueError("Asset outside checkout")
        target = out / p
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, target)
    for old,new in (('package/unique_name="com.orom.stillwaters"',f'package/unique_name="{APP_ID}"'),
                    ('package/name="OROM"','package/name="OROM Sprint"'),
                    ('package/signed=true','package/signed=false')):
        if preset.count(old) != 1:
            raise ValueError("Unexpected production preset: " + old)
        preset = preset.replace(old,new)
    preset,n=re.subn(r'^version/code=\d+$',f'version/code={code}',preset,flags=re.M)
    if n != 1:
        raise ValueError("Unexpected version")
    (out / "export_presets.cfg").write_text(preset)
    version=re.search(r'^config/version="([^"]+)"', project, re.M)[1]
    identity=dict(source_commit=head,source_tree=tree,version=version,version_code=code,
                  package_name=APP_ID,build_kind="development")
    (out / "assets/build_info.json").write_text(json.dumps(identity,indent=2)+"\n")
    print(f"Staged {len(selected)} inputs; {head} -> {APP_ID} v{code}. APK must be aligned, signed and independently verified.")

if __name__ == "__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("out",type=Path,help="new directory outside the source checkout")
    ap.add_argument("--version-code",type=int,default=28)
    opts=ap.parse_args()
    stage(opts.out,opts.version_code)
