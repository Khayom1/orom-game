#!/usr/bin/env python3
"""Offline OROM character audit. Source-level checks, not a device benchmark."""
from __future__ import annotations

import argparse
import base64
import hashlib
import io
import json
import math
import struct
import sys
import zipfile
import zlib
from collections import Counter
from pathlib import Path
from urllib.parse import unquote, urlsplit


def require(ok, message):
    if not ok:
        raise ValueError(message)


def integer(value, minimum=0):
    require(type(value) is int and value >= minimum, "invalid integer or count")
    return value


def at(items, index, kind="index"):
    require(integer(index) < len(items), f"{kind} out of range: {index}")
    return items[index]


def sha256(data):
    return hashlib.sha256(data).hexdigest()


COMPONENT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}
NORMALIZE = {5120: 127, 5121: 255, 5122: 32767, 5123: 65535}
MAX_BYTES = 256 * 1024 * 1024
MAX_ROWS = 4_000_000


def unique_keys(pairs):
    d = dict(pairs)
    require(len(d) == len(pairs), "duplicate JSON key")
    return d


def reject_constant(_):
    raise ValueError("invalid JSON number")


def unpack_glb(data):
    require(len(data) >= 20, "truncated GLB")
    require(struct.unpack_from("<4sII", data) == (b"glTF", 2, len(data)), "GLB header")
    offset, chunks = 12, []
    while offset < len(data):
        require(offset + 8 <= len(data), "truncated GLB chunk header")
        size, kind = struct.unpack_from("<I4s", data, offset)
        offset += 8
        require(size % 4 == 0 and offset + size <= len(data), "GLB chunk length")
        chunks.append((kind, data[offset:offset + size]))
        offset += size
    require([k for k, _ in chunks] in ([b"JSON"], [b"JSON", b"BIN\0"]),
            "expected JSON and optional BIN chunks only")
    return chunks[0][1], chunks[1][1] if len(chunks) > 1 else None


class Asset:
    """Local glTF/GLB reader. Accessor rows apply sparse overrides and normalization."""

    def __init__(self, path):
        self.path = Path(path).resolve(strict=True)
        self.files = {}
        self.raw_bytes = 0
        raw = self._read(self.path)
        self.binary = None
        if raw.startswith(b"glTF"):
            raw, self.binary = unpack_glb(raw)
        self.doc = d = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_keys,
                                  parse_constant=reject_constant)
        require(d["asset"]["version"] == "2.0", "expected glTF 2.0")
        self.buffers = []
        for i, buf in enumerate(d.get("buffers", [])):
            size = integer(buf["byteLength"], 1)
            if "uri" in buf:
                b = self.uri(buf["uri"])
                require(len(b) == size, "external buffer byteLength")
            else:
                require(i == 0 and self.binary is not None, "missing buffer URI")
                b = self.binary
                require(size <= len(b) <= size + 3 and not any(b[size:]), "BIN length/padding")
            self.buffers.append(memoryview(b)[:size])
        require(self.binary is None or (self.buffers and "uri" not in d["buffers"][0]),
                "unreferenced BIN chunk")
        for i in range(len(d.get("bufferViews", []))):
            self.view(i)

    def _read(self, path):
        relative = path.relative_to(self.path.parent).as_posix()
        if relative not in self.files:
            require(path.is_file() and self.raw_bytes + path.stat().st_size <= MAX_BYTES,
                    "not a file or input exceeds 256 MiB")
            self.files[relative] = path.read_bytes()
            self.raw_bytes += len(self.files[relative])
        return self.files[relative]

    def uri(self, uri):
        require(isinstance(uri, str), "URI must be a string")
        if uri.startswith("data:"):
            header, data = uri.split(",", 1)
            require(header.endswith(";base64"), "only base64 data URIs are supported")
            return base64.b64decode(data, validate=True)
        url = urlsplit(uri)
        rel = unquote(url.path, errors="strict")
        require(not (url.scheme or url.netloc or url.query or url.fragment)
                and rel and not Path(rel).is_absolute() and "\\" not in rel and ":" not in rel
                and all(x not in ("", ".", "..") for x in rel.split("/")),
                "only simple local dependencies under the asset directory are supported")
        dep = self.path.parent / rel
        require(dep.resolve() == dep, "no symlinked asset dependencies")
        return self._read(dep)

    def view(self, i):
        view = at(self.doc["bufferViews"], i, "bufferView")
        require("EXT_meshopt_compression" not in view.get("extensions", {}),
                "decode meshopt before review")
        buf = at(self.buffers, view["buffer"], "buffer")
        offset = integer(view.get("byteOffset", 0))
        n = integer(view["byteLength"], 1)
        require(offset + n <= len(buf), "view outside buffer")
        if "byteStride" in view:
            stride = integer(view["byteStride"], 4)
            require(stride <= 252 and stride % 4 == 0, "invalid bufferView stride")
        return buf[offset:offset+n]

    def accessor(self, i):
        return at(self.doc["accessors"], i, "accessor")

    def _unpack(self, block, count, component, width, *, dense=False):
        key = block["bufferView"]
        data = self.view(key)
        view = self.doc["bufferViews"][key]
        fmt = struct.Struct("<" + COMPONENT[component] * width)
        offset = integer(block.get("byteOffset", 0))
        stride = view.get("byteStride", fmt.size)
        size = fmt.size // width
        require((dense or "byteStride" not in view) and stride >= fmt.size
                and offset % size == (view.get("byteOffset", 0) + offset) % size == 0
                and offset + (count - 1) * stride + fmt.size <= len(data),
                "misaligned or out-of-bounds accessor")
        for i in range(count):
            yield fmt.unpack_from(data, offset + i * stride)

    def rows(self, i):
        a = self.accessor(i)
        count = integer(a["count"], 1)
        require(count <= MAX_ROWS, "accessor row limit exceeded")
        width, component = WIDTH[a["type"]], a["componentType"]
        require(component in COMPONENT and (not a["type"].startswith("MAT") or component == 5126),
                "accessor format")
        normalize = a.get("normalized", False)
        require(type(normalize) is bool and (not normalize or component in NORMALIZE),
                "invalid normalized component")
        if "bufferView" in a:
            data = self._unpack(a, count, component, width, dense=True)
        else:
            require(a.get("byteOffset", 0) == 0 and "sparse" in a, "no accessor data")
            data = ((0,) * width for _ in range(count))
        if "sparse" in a:
            sparse = a["sparse"]
            size = integer(sparse["count"], 1)
            idx = sparse["indices"]
            require(size <= count and idx["componentType"] in (5121, 5123, 5125),
                    "sparse accessor indices")
            indices = self._unpack(idx, size, idx["componentType"], 1)
            values = self._unpack(sparse["values"], size, component, width)
            changes = zip(indices, values)
        else:
            changes = iter(())
        index, value = next(changes, ((count,), None))
        for j, row in enumerate(data):
            if index[0] == j:
                row = value
                index, value = next(changes, ((count,), None))
                require(index[0] > j, "unsorted sparse indices")
            if normalize:
                row = tuple(max(-1.0, x / NORMALIZE[component]) for x in row)
            if component == 5126:
                require(all(math.isfinite(x) for x in row), "nonfinite accessor value")
            yield row
        require(value is None, "sparse index out of bounds")

    def image_data(self, i):
        image = at(self.doc["images"], i, "image")
        require(("uri" in image) != ("bufferView" in image), "ambiguous or missing image data")
        if "uri" in image:
            return self.uri(image["uri"])
        require("mimeType" in image, "embedded image needs mimeType")
        return self.view(image["bufferView"]).tobytes()


# Per-whole-asset provisional targets. They are not device measurements.
MIB = 1024 * 1024
LIMITS = {
    "close": dict(triangles=32000, surfaces=12, materials=12, joints=128, max_influences=4,
                  max_texture_side=2048, rgba8_mip_bytes=48*MIB, raw_bytes=10*MIB, zip_bytes=4*MIB),
    "world": dict(triangles=9500, surfaces=6, materials=6, joints=96, max_influences=4,
                  max_texture_side=1024, rgba8_mip_bytes=20*MIB, raw_bytes=6*MIB, zip_bytes=2*MIB),
    "crowd": dict(triangles=2400, surfaces=3, materials=3, joints=64, max_influences=4,
                  max_texture_side=512, rgba8_mip_bytes=4*MIB, raw_bytes=1536*1024, zip_bytes=512*1024),
}
STOCK_BONES = ("Pelvis Head Spine Spine1 Spine2".split() +
               [f"{side} {part}" for side in ("L", "R")
                for part in ("UpperArm", "Forearm", "Hand", "Thigh", "Calf", "Foot")])
STOCK_LOOPS = "idle idle_breathe idle_look_around walk stroll run sit_chair_idle talk listen phone_text phone_talk".split()


def package(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as z:
        for name, data in sorted(files.items()):
            info = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            z.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    return out.getvalue()


def image_stats(asset, i):
    try:
        from PIL import Image
    except ImportError as e:
        raise ValueError("install Pillow to decode image payloads") from e
    raw = asset.image_data(i)
    with Image.open(io.BytesIO(raw), formats=["PNG", "JPEG", "WEBP"]) as picture:
        w, h = picture.size
        require(0 < w <= 8192 and 0 < h <= 8192 and w*h <= 4096**2, "image exceeds audit limits")
        require(getattr(picture, "n_frames", 1) == 1, "animated texture")
        expected = Image.MIME[picture.format]
        require(asset.doc["images"][i].get("mimeType", expected) == expected, "image MIME mismatch")
        picture.load()
    a, b, rgba8, block16 = w, h, 0, 0
    while True:
        rgba8 += a * b * 4
        block16 += ((a + 3) // 4) * ((b + 3) // 4) * 16
        if a == b == 1:
            break
        a, b = max(1, a // 2), max(1, b // 2)
    return {"image": i, "size": [w, h], "mime": expected, "encoded_bytes": len(raw),
            "sha256": sha256(raw), "rgba8_mip_bytes": rgba8, "block4x4_16B_mip_bytes": block16}


def reachable(doc):
    nodes = doc["nodes"]
    roots = at(doc["scenes"], doc.get("scene", 0), "scene")["nodes"]
    seen, pending = set(), list(roots)
    while pending:
        i = pending.pop()
        node = at(nodes, i, "node")
        require(i not in seen, "cycle, duplicate child or multiple parents in scene")
        seen.add(i)
        pending.extend(node.get("children", []))
        require("EXT_mesh_gpu_instancing" not in node.get("extensions", {}), "instancing unsupported")
        for field, size in (("translation", 3), ("scale", 3), ("rotation", 4), ("matrix", 16)):
            if field in node:
                v = node[field]
                require(len(v) == size and all(math.isfinite(x) for x in v), "invalid node transform")
        require(not ("matrix" in node and any(x in node for x in ("rotation", "translation", "scale"))),
                "node has both TRS and matrix")
        if "rotation" in node:
            require(abs(math.hypot(*node["rotation"])-1) <= .002, "non-unit node rotation")
    return seen


def joints_for(asset, idx, seen):
    skin = at(asset.doc["skins"], idx, "skin")
    joints = skin["joints"]
    require(joints and len(set(joints)) == len(joints) and all(integer(x) in seen for x in joints),
            "skin has duplicate or unreachable joints")
    if "skeleton" in skin:
        require(integer(skin["skeleton"]) in seen, "unreachable skeleton root")
    if "inverseBindMatrices" in skin:
        i = skin["inverseBindMatrices"]
        m = asset.accessor(i)
        require(m["type"] == "MAT4" and m["componentType"] == 5126 and m["count"] == len(joints),
                "inverse bind matrix count or type")
        for r in asset.rows(i):
            require(r[3::4] == (0., 0., 0., 1.), "invalid inverse bind matrix")
            det = (r[0]*(r[5]*r[10]-r[6]*r[9]) - r[4]*(r[1]*r[10]-r[2]*r[9])
                   + r[8]*(r[1]*r[6]-r[2]*r[5]))
            require(abs(det) > 1e-12, "singular inverse bind matrix")
    return joints


def inspect_weights(asset, attrs, joint_count):
    sets = [k for k in range(2) if f"JOINTS_{k}" in attrs]
    related = {k for k in attrs if k.startswith(("WEIGHTS_", "JOINTS_"))}
    require(sets in ([0], [0, 1]) and related == {f"{t}_{k}" for t in ("JOINTS", "WEIGHTS") for k in sets},
            "missing or unmatched skinning attribute sets")
    streams = []
    for k in sets:
        ji, wi = attrs[f"JOINTS_{k}"], attrs[f"WEIGHTS_{k}"]
        j, w = asset.accessor(ji), asset.accessor(wi)
        require(j["type"] == w["type"] == "VEC4" and j["componentType"] in (5121, 5123)
                and not j.get("normalized") and (w["componentType"] == 5126 or
                (w["componentType"] in (5121, 5123) and w.get("normalized"))), "skinning format")
        streams.extend((asset.rows(ji), asset.rows(wi)))
    maximum, weighted = 0, set()
    for item in zip(*streams, strict=True):
        total, used = 0., set()
        for ids, values in zip(item[::2], item[1::2]):
            for i, value in zip(ids, values):
                require(i < joint_count and 0 <= value <= 1.00001, "invalid joint index or weight")
                if value > 0:
                    require(i not in used, "duplicate nonzero joint influence")
                    used.add(i)
                total += value
        require(abs(total - 1) <= .002, "weights do not sum to one")
        maximum = max(maximum, len(used))
        weighted.update(used)
    return maximum, weighted


def material_refs(doc, material, attrs):
    mat = {} if material is None else at(doc["materials"], material, "material")
    pbr = mat.get("pbrMetallicRoughness", {})
    refs = {}
    for field, data in (("baseColorTexture", pbr), ("metallicRoughnessTexture", pbr),
                        ("normalTexture", mat), ("occlusionTexture", mat), ("emissiveTexture", mat)):
        if field not in data:
            continue
        slot = data[field]
        tx = at(doc["textures"], slot["index"], "texture")
        uv = slot.get("extensions", {}).get("KHR_texture_transform", {}).get("texCoord", slot.get("texCoord", 0))
        uv_key = f"TEXCOORD_{integer(uv)}"
        require(uv_key in attrs and at(doc["accessors"], attrs[uv_key])["type"] == "VEC2",
                "referenced UV set is absent")
        if "sampler" in tx:
            at(doc["samplers"], tx["sampler"], "sampler")
        source = tx.get("extensions", {}).get("EXT_texture_webp", tx)["source"]
        at(doc["images"], source, "texture image")
        refs[field] = source
    return refs


def inspect_animation(asset, anim, seen):
    targets = set()
    require(anim["channels"], "empty animation")
    for channel in anim["channels"]:
        sampler = at(anim["samplers"], channel["sampler"], "animation sampler")
        target = channel["target"]
        node, path = integer(target["node"]), target["path"]
        require(node in seen and (node, path) not in targets, "unreachable or duplicate animation target")
        targets.add((node, path))
        interp = sampler.get("interpolation", "LINEAR")
        require(interp in ("LINEAR", "STEP", "CUBICSPLINE"), "unknown interpolation")
        times = asset.accessor(sampler["input"])
        values = asset.accessor(sampler["output"])
        require(times["type"] == "SCALAR" and times["componentType"] == 5126,
                "incorrect animation time type")
        last = -1
        for (t,) in asset.rows(sampler["input"]):
            require(t >= 0 and t > last, "animation keys not strictly increasing")
            last = t
        expected = {"translation": "VEC3", "scale": "VEC3", "rotation": "VEC4", "weights": "SCALAR"}[path]
        multiplier = 3 if interp == "CUBICSPLINE" else 1
        if path == "weights":
            mesh = at(asset.doc["meshes"], asset.doc["nodes"][node]["mesh"])
            multiplier *= len(mesh["primitives"][0]["targets"])
        require(values["count"] == multiplier * times["count"] and values["type"] == expected,
                "animation key dimensions")
        for k, row in enumerate(asset.rows(sampler["output"])):
            if path == "rotation" and (multiplier == 1 or k % 3 == 1):
                require(abs(math.hypot(*row) - 1) <= .002, "non-unit animation rotation")


def audit(path, profile="world"):
    a = Asset(path)
    d = a.doc
    allowed = {"KHR_texture_transform", "KHR_materials_unlit", "KHR_materials_ior",
               "KHR_materials_specular", "EXT_texture_webp"}
    require(not (set(d.get("extensionsRequired", [])) - allowed), "unsupported required glTF extension")
    seen = reachable(d)
    images = [image_stats(a, i) for i in range(len(d.get("images", [])))]
    skins, materials, weighted, joints, used_images = {}, set(), set(), set(), set()
    stats = Counter(dict(vertices=0, triangles=0, surfaces=0, mesh_instances=0,
                         skinned_surfaces=0, textured_surfaces=0, normal_mapped_surfaces=0,
                         max_influences=0, morph_targets=0))
    for ni in sorted(seen):
        node = d["nodes"][ni]
        if "mesh" not in node:
            require("skin" not in node, "skin without mesh")
            continue
        stats["mesh_instances"] += 1
        mesh = at(d["meshes"], node["mesh"], "mesh")
        require(mesh["primitives"], "empty mesh")
        if "skin" in node:
            si = integer(node["skin"])
            if si not in skins:
                skins[si] = joints_for(a, si, seen)
                joints.update(skins[si])
        morphs = len(mesh["primitives"][0].get("targets", []))
        stats["morph_targets"] += morphs
        for p in mesh["primitives"]:
            require(p.get("mode", 4) == 4 and "KHR_draco_mesh_compression" not in p.get("extensions", {}),
                    "expected decoded TRIANGLES")
            attrs = p["attributes"]
            pos = a.accessor(attrs["POSITION"])
            norm = a.accessor(attrs["NORMAL"])
            require(pos["type"] == norm["type"] == "VEC3" and pos["componentType"] == norm["componentType"] == 5126,
                    "require float positions and normals")
            n = integer(pos["count"], 3)
            for k, idx in attrs.items():
                require(a.accessor(idx)["count"] == n, "attribute count mismatch")
                if not k.startswith(("WEIGHTS_", "JOINTS_")):
                    for row in a.rows(idx):
                        if k == "NORMAL":
                            require(abs(math.hypot(*row)-1) <= .02, "non-unit normal")
            require(len(p.get("targets", [])) == morphs, "inconsistent morph count")
            for target in p.get("targets", []):
                for idx in target.values():
                    require(a.accessor(idx)["count"] == n, "morph target size")
                    for _ in a.rows(idx):
                        pass
            count = n
            if "indices" in p:
                idx = a.accessor(p["indices"])
                require(idx["type"] == "SCALAR" and idx["componentType"] in (5121, 5123, 5125)
                        and not idx.get("normalized"), "index format")
                limit = 2 ** (8*struct.calcsize("<" + COMPONENT[idx["componentType"]])) - 1
                require(all(i < min(n, limit) for (i,) in a.rows(p["indices"])), "index outside primitive")
                count = idx["count"]
            require(count % 3 == 0, "incomplete triangle")
            stats["vertices"] += n
            stats["triangles"] += count // 3
            stats["surfaces"] += 1
            if "skin" in node:
                stats["skinned_surfaces"] += 1
                maximum, used = inspect_weights(a, attrs, len(skins[si]))
                weighted.update(skins[si][j] for j in used)
                stats["max_influences"] = max(maximum, stats["max_influences"])
            else:
                require(not any(x.startswith(("WEIGHTS_", "JOINTS_")) for x in attrs),
                        "joint data without skin")
            m = p.get("material")
            refs = material_refs(d, m, attrs)
            materials.add(m)
            used_images.update(refs.values())
            stats["textured_surfaces"] += int("baseColorTexture" in refs)
            stats["normal_mapped_surfaces"] += int("normalTexture" in refs)
    require(stats["skinned_surfaces"] > 0 and len(weighted) >= 2, "no deformable skinned character")
    animations = d.get("animations", [])
    for anim in animations:
        inspect_animation(a, anim, seen)
    clips = {x.get("name") for x in animations}
    names = {d["nodes"][i].get("name") for i in joints}
    archive = package(a.files)
    stats.update(dict(materials=len(materials), skins=len(skins), joints=len(joints),
                      weighted_joints=len(weighted), animations=len(animations), images=len(images),
                      used_pbr_images=len(used_images), max_texture_side=max((max(x["size"]) for x in images), default=0),
                      raw_bytes=a.raw_bytes, zip_bytes=len(archive)))
    for k in ("encoded_bytes", "rgba8_mip_bytes", "block4x4_16B_mip_bytes"):
        stats[k] = sum(im[k] for im in images)
    over = {k: {"actual": stats[k], "max": cap} for k, cap in LIMITS[profile].items() if stats[k] > cap}
    notes = []
    if not stats["textured_surfaces"]:
        notes.append("No base color texture; do not treat this as a visual pass.")
    if stats["skinned_surfaces"] < stats["surfaces"]:
        notes.append("Unskinned attachments: verify parent binding and motion.")
    if not animations:
        notes.append("No embedded animation. Test external motion separately.")
    if set(d.get("extensionsUsed", [])) - allowed:
        notes.append("Optional extensions present; counts cover core PBR slots only.")
    return {"schema": "orom-character-audit-1", "asset": a.path.name, "profile": profile,
            "source_sha256": sha256(a.files[a.path.name]), "file_count": len(a.files),
            "zip_sha256": sha256(archive), "zlib": zlib.ZLIB_RUNTIME_VERSION,
            "metrics": dict(stats), "images": images, "over_budget": over,
            "missing_stock_bone_names": ["Bip01 " + n for n in STOCK_BONES if "Bip01 " + n not in names],
            "missing_stock_loop_names": [n for n in STOCK_LOOPS if n not in clips],
            "notes": notes, "structure": "pass", "budget": "review" if over else "within",
            "visual_acceptance": "unverified", "game_integration": "unverified", "device": "unverified"}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("models", nargs="+", type=Path)
    parser.add_argument("--profile", choices=tuple(LIMITS), default="world")
    parser.add_argument("--strict-budget", action="store_true", help="return 2 on provisional limit excess")
    args = parser.parse_args(argv)
    results, invalid, over = [], False, False
    for path in args.models:
        try:
            result = audit(path, args.profile)
            over |= bool(result["over_budget"])
        except (ValueError, KeyError, IndexError, TypeError, AttributeError, OSError,
                OverflowError, RecursionError, struct.error, SyntaxError) as e:
            invalid = True
            result = {"asset": path.name, "structure": "fail", "reason": str(e)}
        results.append(result)
    print(json.dumps(results, ensure_ascii=True, sort_keys=True, indent=2))
    return 1 if invalid else (2 if args.strict_budget and over else 0)


if __name__ == "__main__":
    sys.exit(main())
