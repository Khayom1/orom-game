#!/usr/bin/env python3
"""Regenerate the Chashmasor plan from a trusted OROM checkout. Python 3.9+,
Godot 4.6.3, no Python modules outside the standard library. Inkscape only for PNG.
"""

import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parents[1]


def command(args, env):
    result = subprocess.run(
        args, capture_output=True, text=True, encoding="utf-8", errors="replace", env=env, timeout=60
    )
    if result.returncode or "ERROR:" in result.stderr:
        raise SystemExit(result.stderr or result.stdout or "Builder exited unexpectedly.")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--project", type=Path, default=DEFAULT_ROOT)
    cli.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    cli.add_argument("--svg", type=Path, help="Defaults to docs/chashmasor-plan/plan.svg")
    cli.add_argument("--png", type=Path, help="Optional raster output; requires Inkscape.")
    cli.add_argument("--width", type=int, default=2180, help="Raster width in pixels")
    cli.add_argument("--report", type=Path, help="Optional JSON with sources, route and label checks")
    cli.add_argument("--check", action="store_true", help="Compare the saved SVG, do not modify it")
    args = cli.parse_args()
    root = args.project.resolve()
    dest = args.svg or root / "docs" / "chashmasor-plan" / "plan.svg"
    if not (root / "project.godot").exists():
        cli.error("Use --project to select an OROM checkout.")
    if not shutil.which(args.godot):
        cli.error("Specify Godot using --godot PATH or GODOT.")
    if args.png and not shutil.which("inkscape"):
        cli.error("Install Inkscape to request optional PNG conversion.")
    if not 300 <= args.width <= 5000:
        cli.error("--width must be 300 to 5000.")
    if not __debug__:
        cli.error("Do not disable assertions on the layout checks.")

    with tempfile.TemporaryDirectory(prefix="orom-plan-") as folder:
        tmp = Path(folder)
        env = os.environ.copy()
        for variable in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            directory = tmp / variable
            directory.mkdir()
            env[variable] = str(directory)
        env["GODOT_SILENCE_ROOT_WARNING"] = "1"
        (tmp / "project.godot").write_text('config_version=5\n[application]\nconfig/name="OROM plan"\n')
        (tmp / "game").mkdir()
        sources = {}
        for item in ("rural_layout", "rural_anchors", "village_layout", "shore", "phone_map"):
            filename = "game/" + item + ".gd"
            shutil.copyfile(root / filename, tmp / filename)
            sources[filename] = hashlib.sha256((tmp / filename).read_bytes()).hexdigest()
        # A clean, isolated temporary project avoids importing meshes, opening
        # saved games or writing export products and editor files in the game.
        shutil.copyfile(HERE / "export.gd", tmp / "export.gd")
        command(
            [
                args.godot,
                "--headless",
                "--quit-after",
                "5",
                "--path",
                str(tmp),
                "--script",
                "res://export.gd",
            ],
            env,
        )
        # Only the literal triples are read. Do not import the game renderer or its
        # binary materials to recover the small, fixed set of tree locations.
        grove_source = root / "game" / "chashmasor_town.gd"
        body = grove_source.read_text(encoding="utf-8").split("func _groves(", 1)[1]
        array = body.split("for item in ", 1)[1].split("]:", 1)[0] + "]"
        trees = ast.literal_eval(array)
        if not trees or not all(len(q) == 3 for q in trees):
            raise SystemExit("Review the changed grove data in chashmasor_town.gd")
        sources["game/chashmasor_town.gd"] = hashlib.sha256(grove_source.read_bytes()).hexdigest()
        (tmp / "trees.json").write_text(json.dumps(trees))
        command([sys.executable, str(HERE / "draw.py"), str(tmp)], env)
        generated = tmp / "plan.svg"
        output = generated.read_bytes()
        if args.check:
            if not dest.is_file() or dest.read_bytes() != output:
                raise SystemExit("Plan does not match the current game; regenerate and visually review.")
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(output)
        report = json.loads((tmp / "checks.json").read_text(encoding="utf-8"))
        report["source_sha256"] = sources
        if args.report:
            args.report.parent.mkdir(parents=True, exist_ok=True)
            args.report.write_text(
                json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
            )
        if args.png:
            command(
                [
                    "inkscape",
                    "--export-type=png",
                    "--export-width=" + str(args.width),
                    "--export-filename=" + str(tmp / "plan.png"),
                    str(generated),
                ],
                env,
            )
            args.png.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(tmp / "plan.png", args.png)
        count = sum(row["samples"] for row in report["survey"].values())
        print(
            f"{len(report['observed_phone_links'])} public routes / {count} surface samples / "
            f"{len(report['labels'])} labels / SHA-256 {report['sha256']}"
        )


if __name__ == "__main__":
    main()
