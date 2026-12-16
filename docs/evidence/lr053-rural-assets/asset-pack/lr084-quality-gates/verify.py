"""LR-084 / LR-085: local, read-only gate for the 11 frozen J2 slices.

Use an isolated directory containing the exact additive union, never the live
game project. No network, checkout, subprocess, dynamic import or build step.
Only the trusted reviewed copy of this script and its lock are gate inputs.
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys

ROOT = "e9421b6f6cc0d0ed65f31fcba5396abb15728cd9"
LOCK_SHA256 = "5b8fc5e68126a1409be6bc048ecc4545af34be12b34c62c973233806eb9da5c6"
ASSET = "assets/rural/reference_pack_lr053/"
PROOF = "docs/evidence/lr053-rural-assets/"
PACK = PROOF + "asset-pack/"
PLACEMENT = PACK + "lr080/placement/"
PARENT = {49: None, 64: 49, 69: 64, 76: 64, 79: 64, 80: 64,
          82: 64, 88: 64, 92: 76, 93: 64, 94: 64}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def load_lock(raw):
    require(sha256(raw) == LOCK_SHA256, "lock differs from review pin")
    lock = json.loads(raw)
    require(lock["schema"] == "orom.j2.review-lock.v1", "format")
    rows = lock["packages"]
    require([row["pr"] for row in rows] == list(PARENT), "package order")
    heads, files = {None: ROOT}, {}
    for row in rows:
        pr = row["pr"]
        require(row["base"] == heads[PARENT[pr]], f"base #{pr}")
        heads[pr] = row["head"]
        for path, (mode, oid, size) in row["files"].items():
            require(path.startswith((ASSET, PACK, PROOF + "references/"))
                    and not set(path.split("/")) & {"", ".", ".."}
                    and "\\" not in path and mode == "100644", "unscoped file")
            require(path not in files, "overlapping files")
            files[path] = (pr, oid, size)
    return heads, files


def read_bundle(root, files):
    require(root.is_dir() and not root.is_symlink(), "expected isolated directory")
    data = {}
    # Reject unexpected files, symlinks, device nodes and empty extra trees.
    parents = {str(p) for path in files for p in Path(path).parents}
    for entry in root.rglob("*"):
        path = entry.relative_to(root).as_posix()
        require(not entry.is_symlink(), "symlink")
        if entry.is_dir():
            require(path in parents, "unexpected directory")
            continue
        require(path in files and entry.is_file(), "unexpected file")
        stat = entry.stat()
        require(not stat.st_mode & 0o111, "executable file")
        require(stat.st_size == files[path][2], f"length: {path}")
        data[path] = entry.read_bytes()
    return data


def verify_bytes(data, files):
    require(data.keys() == files.keys(), "incomplete or expanded bundle")
    for path, (_, oid, size) in files.items():
        require(len(data[path]) == size and blob(data[path]) == oid,
                f"blob mismatch: {path}")


def triangles(data):
    magic, version, length, n, kind = struct.unpack_from("<4sIII4s", data)
    require((magic, version, length, kind) == (b"glTF", 2, len(data), b"JSON"), "GLB")
    doc = json.loads(data[20:20+n])
    require(not any("uri" in entry for k in ("buffers", "images")
                    for entry in doc.get(k, [])), "external dependency")
    total = 0
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            count = doc["accessors"][p["indices"]]["count"]
            require(p.get("mode", 4) == 4 and count > 0 and count % 3 == 0, "triangles")
            total += count // 3
    require(total > 0, "empty mesh")
    return total


def geometry(data, heads):
    tri = {p: triangles(b) for p, b in data.items() if p.endswith(".glb")}
    pairs = {p: p[:-9] + "_far.glb" for p in tri if p.endswith("_near.glb")}
    require(len(pairs) == 87 and len(tri) == 177, "pair count")
    require(all(tri[far] < tri[near] for near, far in pairs.items()), "LOD reduction")
    prefix = ASSET + "lr080/ground-lod/"
    index = json.loads(data[prefix + "inventory.json"])
    require(index["base"] == heads[64] and index["replacement_tier"] == "far", "LOD base")
    patched = pairs.copy()
    for variant in index["assets"].values():
        near, old, new = (variant[key] for key in ("source_near", "source_far", "far"))
        for pin in near, old:
            require(blob(data[pin["file"]]) == pin["git_blob"], "LOD source")
        path = prefix + new["file"]
        require(patched[near["file"]] == old["file"] and path not in patched.values(),
                "ambiguous substitution")
        require(sha256(data[path]) == new["sha256"] and len(data[path]) <= new["byte_cap"]
                and tri[path] == new["triangles"] <= new["triangle_cap"]
                and tri[path] < tri[near["file"]], "LOD cap")
        patched[near["file"]] = path
    require(set(tri) == set(pairs) | set(pairs.values()) | set(patched.values()), "orphan")
    return {"pairs": len(pairs), "near": sum(tri[p] for p in pairs),
            "far": sum(tri[p] for p in pairs.values()),
            "far_with_3_swaps": sum(tri[p] for p in patched.values())}


def mip_bytes(w, h):
    # Three maps: ETC2 RGB8 / EAC RG11 / EAC R11 = 8 + 16 + 8 per 4x4 block.
    n = 0
    while True:
        n += ((w + 3) // 4) * ((h + 3) // 4) * 32
        if (w, h) == (1, 1):
            return n
        w, h = max(w // 2, 1), max(h // 2, 1)


def surfaces(data, heads):
    base, alt = ASSET + "lr074/", ASSET + "lr080/materials/"
    old, new = (json.loads(data[x + "inventory.json"]) for x in (base, alt))
    require(old["base"] == heads[64] and new["base"] == heads[76], "material base")
    first = {m["id"]: m for m in old["materials"]}
    require((len(first), len(new["materials"])) == (8, 2), "map count")
    totals = {}
    for folder, items in ((base, first), (alt, new["materials"])):
        for name, item in items.items():
            size = tuple(item.get("size", old["pixels"]))
            require(set(item["maps"]) == {"albedo", "normal", "roughness"}, "map set")
            for entry in item["maps"].values():
                raw = data[folder + entry["file"]]
                require(len(raw) == entry["bytes"] and sha256(raw) == entry["sha256"]
                        and raw[:8] == b"\x89PNG\r\n\x1a\n"
                        and struct.unpack_from(">II", raw, 16) == size, "map or dimensions")
            if folder == alt:
                require(item["prior"] in first and mip_bytes(*size) ==
                        item["estimated_full_mips_etc2_eac"], "alternate budget")
            totals[name] = mip_bytes(*size)
    prior = {m["prior"] for m in new["materials"].values()}
    require(len(prior) == 2, "overlapping alternatives")
    base_only = sum(totals[k] for k in first)
    return {"eight_base": base_only, "eight_with_2_swaps": sum(totals.values()) -
            sum(totals[k] for k in prior), "all_ten": sum(totals.values())}


def guidance(data, heads):
    pins = json.loads(data[PACK + "lr075/sources.json"])
    require({p["pr"] for p in pins.values()} == {64, 76, 79, 80, 82} and
            all(heads[p["pr"]] == p["sha"] for p in pins.values()), "gallery revision")
    raw = data[PLACEMENT + "placement_inputs.json"]
    sources = json.loads(raw)["sources"]
    report = json.loads(data[PLACEMENT + "placement_report.json"])
    require(sha256(raw) == report["input_sha256"], "placement input")
    checked = 0
    for src in sources.values():
        require(src["commit"] == heads[src["pr"]], "placement revision")
        for path, digest in src["files"].items():
            require(sha256(data[path]) == digest, "placement source")
            checked += 1
    require(checked == 24, "placement coverage")
    low = report["layouts"]["orchard_low"]
    datum = next(g for g in low["grades"] if g["grade_range_m"] == [0, 0])
    require(datum["any_yaw_margin_m"] < report["policy"]["reference_extra_buffer_m"]
            <= datum["shown_yaw_margin_m"], "low-tree negative control")
    return {"placement_source_hashes": checked, "low_apricot_at_4m_any_yaw": "HOLD"}


def check(root):
    raw = Path(__file__).with_name("assets.lock.json").read_bytes()
    heads, files = load_lock(raw)
    data = read_bundle(root, files)
    verify_bytes(data, files)
    return {"locked_files": len(data), "bytes": sum(map(len, data.values())),
            "asset_bytes": sum(len(b) for p, b in data.items() if p.startswith(ASSET)),
            "triangles": geometry(data, heads),
            "modeled_surface_mip_bytes": surfaces(data, heads),
            "handoff": guidance(data, heads), "result": "STATIC_BUNDLE_MATCH",
            "game_integration": "NOT_TESTED", "apk_authorized": False}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    try:
        print(json.dumps(check(parser.parse_args().bundle), indent=2, sort_keys=True))
    except (OSError, ValueError, KeyError, TypeError, IndexError, struct.error) as exc:
        sys.exit(f"REJECT: {exc}")
