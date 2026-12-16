"""Offline catalog for the six pinned OROM JARVIS 3 visual packages."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unicodedata

BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
LICENSE = "Original work created for Khayom / OROM; no external asset permissions required. No separate third-party license asserted."
PROVENANCE = "Original procedural mathematics and geometry; no downloaded assets, extracted game files, or external texture/model inputs."
AF = "assets/jarvis3/"
EF = "docs/evidence/jarvis3/"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key: {key}")
        result[key] = value
    return result


def parse(data):
    return json.loads(data, object_pairs_hook=unique_pairs)


def read(root, path):
    parts = path.split("/")
    require(all(s not in ("", ".", "..") for s in parts), f"invalid path: {path}")
    target = root
    require(not target.is_symlink(), f"symlink: {target}")
    for part in parts:
        target /= part
        require(not target.is_symlink(), f"symlink: {target}")
    require(target.is_file(), f"missing file: {path}")
    return target.read_bytes()


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def blob_sha(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def claim(seen, identifier):
    key = unicodedata.normalize("NFC", identifier).casefold()
    require(key not in seen, f"duplicate canonical asset identifier: {identifier}")
    seen.add(key)
    return identifier


def invoke(args, cwd, env=None):
    p = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, env=env, timeout=90, check=False)
    require(p.returncode == 0, f"{args[0]} failed ({p.returncode}): {p.stdout[-2500:]}")
    return p.stdout


def catalog(root, pins, godot=None):
    require(sorted(x["scope"] for x in pins) == list(range(1, 7)), "expected six unique scopes")
    if godot:
        godot = shutil.which(godot) or str(Path(godot).resolve())
        engine = invoke([godot, "--version"], root).strip().splitlines()[-1]
    else:
        engine = None
    seen, packages, aliases = set(), [], {}
    for p in sorted(pins, key=lambda x: x["scope"]):
        scope, slug = p["scope"], p["slug"]
        require(re.fullmatch(rf"j3-{scope:03d}-[a-z0-9-]+", slug) and p["branch"] == f"jarvis3/{slug}",
                "scope and branch mismatch")
        package, prefix, evidence = root / slug, f"{AF}{slug}/", f"{EF}{slug}/"
        mp = prefix + "MANIFEST.json"
        manifest = parse(read(package, mp))
        require(type(manifest["scope"]) is int and manifest["scope"] == scope
                and manifest["baseline"] == BASE, f"{slug}: manifest identity")
        require(manifest["license"] == LICENSE and manifest["provenance"] == PROVENANCE,
                f"{slug}: unexpected license/provenance")
        files = manifest["files"]
        require(set(p["files"]) == {mp, *(prefix+n for n in files),
                                    *(evidence+n for n in ("README.md","generate.py","verify.py","import_check.gd"))},
                f"{slug}: missing or unexpected locked path")
        entries, total = [], 0
        for name, meta in sorted(files.items()):
            require(re.fullmatch(r"[a-z0-9][a-z0-9_.-]*", name) is not None, "invalid asset name")
            path = prefix + name
            data = read(package, path)
            require(type(meta["size"]) is int and meta == {"size": len(data), "sha256": sha256(data)},
                    f"{slug}: manifest integrity: {name}")
            total += len(data)
            uri = claim(seen, "res://" + path)
            kind = Path(name).suffix
            item = {"id": uri, "format": kind[1:], **meta}
            if kind == ".glb":
                size = struct.unpack_from("<I", data, 12)[0]
                mesh_names = [mesh["name"] for mesh in parse(data[20:20+size])["meshes"]]
                item["mesh_ids"] = []
                for mesh in mesh_names:
                    require(re.fullmatch(r"[a-zA-Z0-9_]+", mesh), "invalid mesh identifier")
                    item["mesh_ids"].append(claim(seen, uri + "#mesh/" + mesh))
                    aliases.setdefault(mesh, []).append(uri + "#mesh/" + mesh)
            if kind == ".tres":
                deps = re.findall(r'^\[ext_resource .*?\bpath="([^"]+)"', data.decode(), re.M)
                require(len(deps) == 3 and len(set(deps)) == 3, f"{uri}: bad dependency list")
                normalized = [dep.removeprefix("./") for dep in deps]
                require(all(d in files and Path(d).suffix in (".png", ".gdshader") for d in normalized),
                        f"{uri}: missing or out-of-package dependency")
                item["dependencies"] = ["res://" + prefix + d for d in normalized]
            entries.append(item)
        limit = (256 if scope == 1 else 512) * 1024
        require(total <= limit, f"{slug}: over budget")
        # Before running inherited source, compare all published blobs, including its scripts.
        for path, sha in sorted(p["files"].items()):
            require(blob_sha(read(package, path)) == sha, f"{slug}: pinned blob changed: {path}")
        for folder in (prefix, evidence):
            require({p.name for p in (package / folder).iterdir()} ==
                    {Path(k).name for k in p["files"] if k.startswith(folder)},
                    f"{slug}: unpinned file or directory")
        clean_env = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}
        result = invoke([sys.executable, "-I", "-B", "-c",
                         "import runpy,sys; sys.path.insert(0,sys.argv[1]); "
                         "sys.argv=sys.argv[2:];runpy.run_path(sys.argv[0],run_name='__main__')",
                         str((package/evidence).resolve()), str((package/evidence/"verify.py").resolve()),
                         str((package/prefix).resolve())], package, clean_env)
        require(f"PASS {slug}:" in result and "PASS deterministic replay and 3 negative cases" in result,
                f"{slug}: missing inherited validator receipt")
        readme = read(package, evidence + "README.md").decode()
        receipt = re.search(r"^- Isolated Godot 4\.8 headless import/load: (.+)$", readme, re.M)
        require(receipt is not None, f"{slug}: missing published headless import receipt")
        status = {"published_evidence": receipt[1], "fixture_blob": p["files"][evidence+"import_check.gd"],
                  "rerun": "not_run"}
        if godot:
            with tempfile.TemporaryDirectory() as tmp:
                project = Path(tmp)
                (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="J3 Catalog Import"\n')
                shutil.copytree(package/prefix, project/prefix)
                shutil.copyfile(package/evidence/"import_check.gd", project/"import_check.gd")
                scratch_env = {**os.environ, "XDG_DATA_HOME": tmp+"/data", "XDG_CACHE_HOME": tmp+"/cache",
                               "XDG_CONFIG_HOME": tmp+"/config"}
                run = [godot, "--headless", "--path", tmp]
                output = invoke([*run, "--editor", "--import"], project, scratch_env)
                result = invoke([*run, "--script", "res://import_check.gd"], project, scratch_env)
                require(not re.search(r"(?m)^(?:SCRIPT )?ERROR:", output+"\n"+result)
                        and f"PASS {slug} " in result, f"{slug}: engine import/load failed: {result[-1200:]}")
                status.update(rerun="passed", engine=engine,
                              result=next(l for l in result.splitlines() if l.startswith(f"PASS {slug} ")))
        packages.append({"scope": scope, "branch": p["branch"], "head": p["head"], "slug": slug,
                         "license": LICENSE, "provenance": PROVENANCE, "bytes": total,
                         "budget_bytes": limit, "inherited_format_replay": "passed", "import": status, "assets": entries})
    require(all(dep in {x["id"] for p in packages for x in p["assets"]}
                for p in packages for x in p["assets"] for dep in x.get("dependencies", [])),
            "unresolved canonical dependency")
    return {"schema_version": 1, "baseline": BASE, "packages": packages,
            "asset_count": sum(len(p["assets"]) for p in packages), "bytes": sum(p["bytes"] for p in packages),
            "scoped_mesh_aliases": {k: v for k,v in sorted(aliases.items()) if len(v)>1},
            "acceptance": {"rendered": "not_run", "project_integration": "not_run", "device": "not_run",
                           "runtime_lod": "not_provided"}}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("packages", type=Path, help="root with one exact materialized directory per package slug")
    ap.add_argument("--godot", help="optional trusted local Godot executable for fresh headless import/load")
    args = ap.parse_args()
    try:
        pins = parse(Path(__file__).with_name("pins.json").read_bytes())
        report = catalog(args.packages.absolute(), pins, args.godot)
        print(json.dumps(report, indent=2, sort_keys=True))
    except (ValueError, OSError, KeyError, TypeError, IndexError, struct.error, subprocess.TimeoutExpired) as err:
        print(f"catalog rejected: {err}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
