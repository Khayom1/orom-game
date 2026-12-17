#!/usr/bin/env python3
"""Offline character review in a disposable Godot project; never touches a game checkout."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ENGINE_SHA = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def check_model(data):
    if len(data) < 24 or struct.unpack_from("<4sII", data) != (b"glTF", 2, len(data)):
        raise ValueError("expected a complete glTF 2 binary")
    n, kind = struct.unpack_from("<I4s", data, 12)
    if kind != b"JSON" or n > len(data) - 20:
        raise ValueError("invalid GLB JSON chunk")
    meta = json.loads(data[20:20+n])
    if not meta.get("meshes") or not meta.get("scenes"):
        raise ValueError("no scene with a mesh")
    if any("uri" in entry for key in ("buffers", "images") for entry in meta.get(key, [])):
        raise ValueError("pack all textures and buffers into the GLB; external URIs not allowed")
    if meta.get("cameras") or "KHR_lights_punctual" in meta.get("extensionsUsed", []):
        raise ValueError("provide the character only, without lights or cameras")


def prepare_stock(source, destination):
    info = json.loads((HERE / "stock.json").read_text())
    for part, expected in info["files"].items():
        data = (source / part).read_bytes()
        git_sha = hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()
        if git_sha != expected:
            raise ValueError("wrong revision of " + part)
        path = destination / part
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_bytes(data)
    return info["commit"]


def run(command, logfile, env, timeout=600):
    with logfile.open("w") as log:
        process = subprocess.run(command, stderr=subprocess.STDOUT, stdout=log,
                                 env=env, timeout=timeout, check=False)
    lines = logfile.read_text(errors="replace").splitlines()
    errors = [x for x in lines if "SCRIPT ERROR:" in x or "ERROR:" in x]
    if process.returncode or errors:
        raise RuntimeError(f"{logfile.name}: return code {process.returncode}\n" +
                           "\n".join(errors[:10] + lines[-8:]))


def foot_probe_ok(report):
    """Check the game's proxy, not visual contact or foot skating."""
    stock = report.get("stock")
    if not report.get("walk_deforms_skin") or not isinstance(stock, dict):
        return False
    if not stock.get("expected_states_observed"):
        return False
    phases = stock["walk_support_ticks"]
    return all(stock["idle_feet_ticks_11_30"][s]["supported_ticks"] >= 18 and
               phases[s + "_only"] >= 5 for s in "LR")


def execute(args, stage):
    out = args.out.resolve()
    if out.exists() and any(out.iterdir()):
        raise ValueError("use a new or empty --out directory for each revision")
    data = args.model.read_bytes()
    check_model(data)
    out.mkdir(parents=True, exist_ok=True)
    result = {"schema": 1, "glb_sha256": hashlib.sha256(data).hexdigest(),
              "glb_bytes": len(data), "stock_checkout_unmodified": True,
              "visual_approval": "not determined", "device": "not tested",
              "game_world": "not launched", "license": "verify before distribution"}
    dest = stage / "assets" / "characters"
    dest.mkdir(parents=True)
    filename = "companion.glb" if args.stock_root else "candidate.glb"
    path = dest / filename
    path.write_bytes(data)
    if args.stock_root:
        result["stock_commit"] = prepare_stock(args.stock_root.resolve(), stage)
    cfg = {"out": str(out), "input": str(path), "stock": bool(args.stock_root),
           "resource": "res://assets/characters/" + filename, "quick": args.quick,
           "capture": args.capture, "identity": args.identity, "yaw": args.yaw, "face_height": args.face_height,
           "portrait_span": args.portrait_span, "threads": args.threads, "samples": args.samples}
    cfg_path = stage / "review-input.json"
    cfg_path.write_text(json.dumps(cfg) + "\n")
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
    env.update({k: str(stage / (".review_" + k)) for k in
                ("XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME")})
    if not args.cycles_only:
        found = shutil.which(args.godot)
        if found is None:
            raise ValueError("set OROM_GODOT or --godot to Godot 4.6.3")
        engine = Path(found).resolve()
        result["engine_sha256"] = digest(engine)
        if result["engine_sha256"] != ENGINE_SHA:
            raise ValueError("requires pinned official Linux x86_64 Godot 4.6.3 executable")
        for name in ("project.godot", "review.gd"):
            shutil.copyfile(HERE / "project" / name, stage / name)
        base = [str(engine), "--path", str(stage)]
        run(base + ["--headless", "--editor", "--import"], out / "import.log", env)
        driver = (["--audio-driver", "Dummy", "--rendering-method", "mobile",
                   "--rendering-driver", "vulkan", "--resolution", "1280x720"]
                  if args.capture else ["--headless"])
        run(base + driver + ["--script", "res://review.gd"], out / "godot.log", env)
        if digest(engine) != ENGINE_SHA:
            raise ValueError("engine changed during test")
        report = json.loads((out / "godot.json").read_text())
        if args.capture and not report["captures"]:
            raise ValueError("no rendered frames")
        result["godot"] = report
        if args.stock_root:
            result["stock_contact_proxy_observed"] = foot_probe_ok(report)
    if args.cycles or args.cycles_only:
        run([args.blender, "-b", "--factory-startup", "--disable-autoexec",
             "--python-exit-code", "2", "--python", str(HERE / "cycles_reference.py"),
             "--", str(cfg_path)], out / "cycles.log", env, timeout=1200)
        result["cycles"] = json.loads((out / "cycles.json").read_text())
    if digest(path) != result["glb_sha256"]:
        raise ValueError("staged model changed")
    result["frames"] = {p.name: digest(p) for p in sorted(out.glob("*.png"))}
    (out / "result.json").write_text(json.dumps(result, indent=2) + "\n")
    print(f'{result["glb_sha256"]}: {len(result["frames"])} frames; {out / "result.json"}')
    if not args.cycles_only and not result["godot"]["walk_deforms_skin"]:
        print("HOLD: no validated walking deformation on imported skin.", file=sys.stderr)
        if args.require_walk or args.require_feet:
            return 4
    if args.stock_root and not result["stock_contact_proxy_observed"]:
        print("HOLD: no stable idle and alternating walk support at stock foot proxies.", file=sys.stderr)
        if args.require_feet:
            return 5
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("model", type=Path)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--godot", default=os.environ.get("OROM_GODOT", "godot"))
    ap.add_argument("--blender", default="blender")
    ap.add_argument("--stock-root", type=Path, help="checkout with the files pinned in stock.json")
    ap.add_argument("--capture", action="store_true", help="requires a real display with Vulkan")
    ap.add_argument("--cycles", action="store_true", help="also capture separate offline Blender views")
    ap.add_argument("--cycles-only", action="store_true", help="offline look-dev only; skip Godot")
    ap.add_argument("--quick", action="store_true", help="front and three-quarter only")
    ap.add_argument("--require-walk", action="store_true", help="exit 4 if deformation is not seen")
    ap.add_argument("--require-feet", action="store_true", help="also require stock sole-proxy contact")
    ap.add_argument("--identity", action="store_true", help="additional no-hair, neutral-face inspection")
    ap.add_argument("--samples", type=int)
    ap.add_argument("--threads", type=int, default=3)
    ap.add_argument("--yaw", type=float, default=0, help="view azimuth in degrees from +Z")
    ap.add_argument("--face-height", type=float, default=0.905, help="fraction above foot origin")
    ap.add_argument("--portrait-span", type=float, default=0.222, help="vertical fraction of height")
    args = ap.parse_args()
    if args.require_feet and not args.stock_root:
        ap.error("--require-feet needs --stock-root")
    if args.cycles_only and (args.capture or args.require_walk or args.stock_root):
        ap.error("--cycles-only does not run Godot; remove conflicting options")
    if not (0 < args.face_height <= 1 and 0 < args.portrait_span <= 1):
        ap.error("face-height and portrait-span must be in (0, 1]")
    if not (1 <= args.threads <= 64 and (args.samples is None or 1 <= args.samples <= 4096)):
        ap.error("invalid renderer settings")
    with tempfile.TemporaryDirectory(prefix="orom-portrait-") as temp:
        return execute(args, Path(temp))


if __name__ == "__main__":
    raise SystemExit(main())
