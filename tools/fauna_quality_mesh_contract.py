#!/usr/bin/env python3
"""Additive FAUNA-03 exported-mesh contract; no Blender or Godot required.

This deliberately accepts a narrow, uncompressed core-glTF export profile, not
every glTF feature. Unsupported extensions, sparse accessors, morphs, external
buffers and animations fail closed. The immutable reference is read by git show.

Transform/skin/accessor rules follow the primary glTF 2.0 specification:
https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html
Sections 3.5.3, 3.6.2, 3.7.2, 3.7.3 and 3.9.4. In particular, skin positions
use joint-global * inverse-bind matrices; a skinned mesh-node transform is not
applied a second time. This checks exported data, not imported/GPU/raster output.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
REFERENCE_COMMIT = "9128dede07eb8beb06a2b84cb4275b5b8950de0b"
ASSET_PATH = "assets/rural_fauna/goat.glb"
MANIFEST_PATH = "assets/rural_fauna/manifest.json"
REFERENCE_SHA256 = "eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3"
MAX_BYTES = 650000  # Strictly less, as required by the existing asset gate.
MAX_TRIANGLES = 12000
MODEL_PLANE_EPSILON_M = 1e-6  # Exported float32 transforms, not a change budget.
NORMAL_LENGTH_EPSILON = 1e-4
EXPECTED_JOINTS = frozenset((
    "root", "body", "neck", "head", "tail", "ear_L", "ear_R",
    "front_L_upper", "front_L_lower", "rear_L_upper", "rear_L_lower",
    "front_R_upper", "front_R_lower", "rear_R_upper", "rear_R_lower",
))
FEET = ("front_L", "front_R", "rear_L", "rear_R")
COMPONENTS = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2),
              5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
DIMENSIONS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
IDENTITY = (1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
            0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)


class ContractError(ValueError):
    """An invalid or unsupported asset, or a changed immutable contract."""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ContractError(message)


def digest(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def integer(value: Any, label: str, minimum: int = 0) -> int:
    require(type(value) is int and value >= minimum, f"{label}: invalid integer")
    return value


def vector(value: Any, size: int, label: str) -> tuple[float, ...]:
    require(isinstance(value, (list, tuple)) and len(value) == size,
            f"{label}: expected {size} components")
    require(all(type(x) in (int, float) and math.isfinite(x) for x in value),
            f"{label}: non-finite or non-numeric component")
    return tuple(float(x) for x in value)


def _pairs(pairs: list[tuple[str, Any]]) -> dict:
    result = {}
    for key, value in pairs:
        require(key not in result, f"JSON: duplicate key {key!r}")
        result[key] = value
    return result


def strict_json(raw: bytes, label: str) -> dict:
    def bad_constant(value: str) -> None:
        raise ContractError(f"{label}: non-finite JSON constant {value}")

    try:
        result = json.loads(raw.decode("utf-8"), object_pairs_hook=_pairs,
                            parse_constant=bad_constant)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ContractError(f"{label}: invalid JSON: {exc}") from exc
    require(isinstance(result, dict), f"{label}: root must be an object")

    def inspect(value: Any, depth: int = 0) -> None:
        require(depth <= 64, f"{label}: excessive nesting")
        if isinstance(value, dict):
            require(not value.get("extensions"), f"{label}: extensions unsupported")
            for child in value.values():
                inspect(child, depth + 1)
        elif isinstance(value, list):
            for child in value:
                inspect(child, depth + 1)
        elif isinstance(value, float):
            require(math.isfinite(value), f"{label}: non-finite JSON number")

    inspect(result)
    return result


def matmul(a: tuple, b: tuple) -> tuple[float, ...]:
    """Column-major 4x4 multiplication, preserving the exported numbers."""
    return tuple(sum(a[k * 4 + row] * b[col * 4 + k] for k in range(4))
                 for col in range(4) for row in range(4))


def transform(matrix: tuple, point: tuple) -> tuple[float, float, float]:
    return tuple(sum(matrix[col * 4 + row] * point[col] for col in range(3))
                 + matrix[12 + row] for row in range(3))


def closest_triangle(point: tuple, a: tuple, b: tuple, c: tuple) -> tuple:
    """Nearest point on a closed triangle, including a degenerate edge/point."""
    def subtract(x, y):
        return tuple(u-v for u, v in zip(x, y))

    def dot(x, y):
        return sum(u*v for u, v in zip(x, y))

    def add_scaled(origin, direction, factor):
        return tuple(x + factor*y for x, y in zip(origin, direction))

    ab, ac, ap = subtract(b, a), subtract(c, a), subtract(point, a)
    cross = (ab[1]*ac[2]-ab[2]*ac[1], ab[2]*ac[0]-ab[0]*ac[2], ab[0]*ac[1]-ab[1]*ac[0])
    if dot(cross, cross) <= 1e-24:
        candidates = []
        for start, end in ((a, b), (b, c), (c, a)):
            edge = subtract(end, start)
            size = dot(edge, edge)
            factor = max(0.0, min(1.0, dot(subtract(point, start), edge)/size)) if size else 0.0
            candidates.append(add_scaled(start, edge, factor))
        return min(candidates, key=lambda value: dot(subtract(point, value), subtract(point, value)))
    d1, d2 = dot(ab, ap), dot(ac, ap)
    if d1 <= 0 and d2 <= 0:
        return a
    bp = subtract(point, b)
    d3, d4 = dot(ab, bp), dot(ac, bp)
    if d3 >= 0 and d4 <= d3:
        return b
    vc = d1*d4-d3*d2
    if vc <= 0 and d1 >= 0 and d3 <= 0:
        return add_scaled(a, ab, d1/(d1-d3))
    cp = subtract(point, c)
    d5, d6 = dot(ab, cp), dot(ac, cp)
    if d6 >= 0 and d5 <= d6:
        return c
    vb = d5*d2-d1*d6
    if vb <= 0 and d2 >= 0 and d6 <= 0:
        return add_scaled(a, ac, d2/(d2-d6))
    va = d3*d6-d5*d4
    if va <= 0 and d4-d3 >= 0 and d5-d6 >= 0:
        return add_scaled(b, subtract(c, b), (d4-d3)/((d4-d3)+(d5-d6)))
    denominator = 1.0/(va+vb+vc)
    return tuple(a[i]+ab[i]*vb*denominator+ac[i]*vc*denominator for i in range(3))


def muzzle_distance_report(marker: tuple, positions: list, head_weights: list,
                           indices: tuple, material: str) -> dict:
    best = {"all_coat": None, "head_affected_coat": None}
    examined = {key: 0 for key in best}
    for offset in range(0, len(indices), 3):
        vertices = [indices[offset+i][0] for i in range(3)]
        point = closest_triangle(marker, *(positions[i] for i in vertices))
        distance = math.sqrt(sum((a-b)**2 for a, b in zip(marker, point)))
        record = {"distance_m": distance, "nearest_model_point": point,
                  "triangle_index": offset // 3, "vertex_indices": vertices,
                  "vertex_head_weights": [head_weights[i] for i in vertices], "material": material}
        categories = ["all_coat"]
        if all(head_weights[i] > 0 for i in vertices):
            categories.append("head_affected_coat")
        for key in categories:
            examined[key] += 1
            if best[key] is None or distance < best[key]["distance_m"]:
                best[key] = record
    return {"marker_model": marker, "nearest": best, "examined_triangles": examined,
            "method": "Closest point on indexed rest-skinned triangles; head subset requires nonzero head influence at each of three vertices.",
            "acceptance": "Report only: unsigned distance has no pass/fail threshold and is not a dynamic drinking or raster-contact proof."}


def affine(matrix: tuple, label: str) -> None:
    require(tuple(matrix[i] for i in (3, 7, 11, 15)) == (0, 0, 0, 1),
            f"{label}: matrix is not affine")
    a, b, c = matrix[0:3], matrix[4:7], matrix[8:11]
    determinant = (a[0] * (b[1] * c[2] - b[2] * c[1])
                   - b[0] * (a[1] * c[2] - a[2] * c[1])
                   + c[0] * (a[1] * b[2] - a[2] * b[1]))
    require(math.isfinite(determinant) and abs(determinant) > 1e-12,
            f"{label}: singular transform")


def local_matrix(node: dict, label: str) -> tuple[float, ...]:
    if "matrix" in node:
        require(not {"translation", "rotation", "scale"}.intersection(node),
                f"{label}: matrix and TRS both present")
        result = vector(node["matrix"], 16, label + ".matrix")
        affine(result, label)
        axes = [result[i:i + 3] for i in (0, 4, 8)]
        for i, j in ((0, 1), (0, 2), (1, 2)):
            denominator = math.sqrt(sum(x*x for x in axes[i]) * sum(x*x for x in axes[j]))
            require(abs(sum(x*y for x, y in zip(axes[i], axes[j]))) <= 1e-6 * denominator,
                    f"{label}: sheared node matrix unsupported")
        return result
    t = vector(node.get("translation", (0, 0, 0)), 3, label + ".translation")
    s = vector(node.get("scale", (1, 1, 1)), 3, label + ".scale")
    x, y, z, w = vector(node.get("rotation", (0, 0, 0, 1)), 4, label + ".rotation")
    require(abs(x*x + y*y + z*z + w*w - 1.0) <= 1e-6,
            f"{label}: rotation quaternion is not unit length")
    # T * R * S, XYZW quaternion; no identity or axis-conversion assumption.
    result = ((1-2*y*y-2*z*z)*s[0], (2*x*y+2*z*w)*s[0], (2*x*z-2*y*w)*s[0], 0.0,
              (2*x*y-2*z*w)*s[1], (1-2*x*x-2*z*z)*s[1], (2*y*z+2*x*w)*s[1], 0.0,
              (2*x*z+2*y*w)*s[2], (2*y*z-2*x*w)*s[2], (1-2*x*x-2*y*y)*s[2], 0.0,
              *t, 1.0)
    affine(result, label)
    return result


@dataclass(frozen=True)
class Accessor:
    spec: dict
    values: tuple[tuple, ...]
    component_type: int
    kind: str
    normalized: bool
    offset: int
    stride: int
    view: dict


class Glb:
    """Strict dense-accessor reader for this small, self-contained export."""

    def __init__(self, raw: bytes):
        require(28 <= len(raw) < MAX_BYTES, f"GLB size must be < {MAX_BYTES} bytes")
        magic, version, length = struct.unpack_from("<III", raw)
        require(magic == 0x46546C67 and version == 2 and length == len(raw),
                "GLB header/version/declared length mismatch")
        chunks = []
        offset = 12
        while offset < len(raw):
            require(offset + 8 <= len(raw), "GLB truncated chunk header")
            size, kind = struct.unpack_from("<II", raw, offset)
            require(size % 4 == 0 and offset + 8 + size <= len(raw),
                    "GLB invalid chunk alignment/bounds")
            chunks.append((kind, raw[offset + 8:offset + 8 + size]))
            offset += 8 + size
        require([kind for kind, _ in chunks] == [0x4E4F534A, 0x004E4942],
                "GLB must contain exactly JSON then BIN chunks")
        self.doc = strict_json(chunks[0][1], "GLB")
        self.binary = chunks[1][1]
        self.raw = raw
        require(isinstance(self.doc.get("asset"), dict)
                and self.doc["asset"].get("version") == "2.0", "glTF version must be 2.0")
        require(self.doc["asset"].get("minVersion") in (None, "2.0"), "unsupported minimum glTF version")
        require(not self.doc.get("extensionsUsed") and not self.doc.get("extensionsRequired"),
                "glTF extensions unsupported by this contract")
        for key in ("animations", "images", "textures", "samplers", "cameras"):
            require(not self.doc.get(key), f"{key} unsupported by this export contract")
        buffers = self.array("buffers")
        require(len(buffers) == 1 and "uri" not in buffers[0], "one embedded buffer required")
        size = integer(buffers[0].get("byteLength"), "buffer.byteLength", 1)
        require(0 <= len(self.binary) - size <= 3, "BIN length/padding mismatch")
        require(not any(self.binary[size:]), "BIN padding must be zero")
        self.views = self.array("bufferViews")
        for i, view in enumerate(self.views):
            require(integer(view.get("buffer"), f"bufferView[{i}].buffer") == 0,
                    f"bufferView[{i}]: invalid buffer")
            start = integer(view.get("byteOffset", 0), f"bufferView[{i}].byteOffset")
            count = integer(view.get("byteLength"), f"bufferView[{i}].byteLength", 1)
            require(start + count <= size, f"bufferView[{i}]: out of buffer bounds")
            if "byteStride" in view:
                stride = integer(view["byteStride"], f"bufferView[{i}].byteStride", 4)
                require(stride <= 252 and stride % 4 == 0, f"bufferView[{i}]: invalid stride")
            require(view.get("target") in (None, 34962, 34963), f"bufferView[{i}]: invalid target")
        self.specs = self.array("accessors")
        self.accessors = tuple(self._decode(i, spec) for i, spec in enumerate(self.specs))

    def array(self, key: str) -> list[dict]:
        value = self.doc.get(key)
        require(isinstance(value, list) and value and all(isinstance(x, dict) for x in value),
                f"glTF.{key}: non-empty object array required")
        return value

    def _decode(self, i: int, spec: dict) -> Accessor:
        label = f"accessor[{i}]"
        require("sparse" not in spec, f"{label}: sparse accessors unsupported")
        view_id = integer(spec.get("bufferView"), label + ".bufferView")
        require(view_id < len(self.views), f"{label}: invalid bufferView")
        view = self.views[view_id]
        component = integer(spec.get("componentType"), label + ".componentType")
        require(component in COMPONENTS, f"{label}: unsupported component type")
        kind = spec.get("type")
        require(isinstance(kind, str) and kind in DIMENSIONS,
                f"{label}: only scalar/vector/float MAT4 supported")
        require(kind != "MAT4" or component == 5126, f"{label}: MAT4 must use FLOAT")
        normalized = spec.get("normalized", False)
        require(type(normalized) is bool, f"{label}: normalized must be boolean")
        require(not normalized or component in (5120, 5121, 5122, 5123),
                f"{label}: invalid normalized component type")
        count = integer(spec.get("count"), label + ".count", 1)
        offset = integer(spec.get("byteOffset", 0), label + ".byteOffset")
        fmt, width = COMPONENTS[component]
        decoder = struct.Struct("<" + fmt * DIMENSIONS[kind])
        stride = view.get("byteStride", decoder.size)
        start = view.get("byteOffset", 0) + offset
        require(offset % width == 0 and start % width == 0 and stride % width == 0,
                f"{label}: component alignment")
        require(stride >= decoder.size, f"{label}: stride smaller than element")
        require(offset + stride * (count - 1) + decoder.size <= view["byteLength"],
                f"{label}: accessor exceeds bufferView bounds")
        raw_values = tuple(decoder.unpack_from(self.binary, start + row * stride) for row in range(count))
        require(all(math.isfinite(x) for row in raw_values for x in row), f"{label}: non-finite binary value")
        for bound, operation in (("min", min), ("max", max)):
            if bound in spec:
                declared = vector(spec[bound], DIMENSIONS[kind], label + "." + bound)
                if component == 5126:
                    try:
                        declared = tuple(struct.unpack("<f", struct.pack("<f", x))[0] for x in declared)
                    except OverflowError as exc:
                        raise ContractError(f"{label}: invalid float bound") from exc
                actual = tuple(operation(row[k] for row in raw_values) for k in range(DIMENSIONS[kind]))
                require(declared == actual, f"{label}: declared {bound} does not match binary data")
        if normalized:
            divisor = {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0}[component]
            values = tuple(tuple(max(x / divisor, -1.0) for x in row) for row in raw_values)
        else:
            values = raw_values
        return Accessor(spec, values, component, kind, normalized, offset, stride, view)

    def accessor(self, index: Any, label: str) -> Accessor:
        index = integer(index, label)
        require(index < len(self.accessors), f"{label}: invalid accessor index")
        return self.accessors[index]


def node_graph(glb: Glb) -> dict:
    nodes = glb.array("nodes")
    require(len(nodes) <= 64, "unexpected node count")
    names = [node.get("name") for node in nodes]
    require(all(isinstance(name, str) and name for name in names) and len(set(names)) == len(names),
            "all exported nodes must have unique names")
    parents: list[int | None] = [None] * len(nodes)
    for i, node in enumerate(nodes):
        children = node.get("children", [])
        require(isinstance(children, list) and all(type(child) is int for child in children)
                and len(children) == len(set(children)),
                f"node {names[i]}: invalid/duplicate children")
        for child in children:
            child = integer(child, f"node {names[i]}.child")
            require(child < len(nodes) and parents[child] is None and child != i,
                    f"node {names[i]}: invalid child/multiple parents")
            parents[child] = i
    locals_ = [local_matrix(node, f"node {names[i]}") for i, node in enumerate(nodes)]
    globals_: dict[int, tuple] = {}
    visiting = set()

    def global_of(i: int) -> tuple:
        require(i not in visiting, "node hierarchy cycle")
        if i not in globals_:
            visiting.add(i)
            parent = parents[i]
            globals_[i] = locals_[i] if parent is None else matmul(global_of(parent), locals_[i])
            visiting.remove(i)
        return globals_[i]

    for i in range(len(nodes)):
        global_of(i)
    scenes = glb.array("scenes")
    require(len(scenes) == 1 and type(glb.doc.get("scene")) is int and glb.doc["scene"] == 0,
            "exactly one default scene required")
    roots = scenes[0].get("nodes")
    require(isinstance(roots, list) and roots, "scene roots missing")
    for root in roots:
        root = integer(root, "scene root")
        require(root < len(nodes) and parents[root] is None, "scene root has parent or invalid index")
    require(len(set(roots)) == len(roots) and set(roots) == {i for i, p in enumerate(parents) if p is None},
            "all exported nodes must belong to the default scene")
    return {name: {"index": i, "parent": None if parents[i] is None else names[parents[i]],
                   "local": locals_[i], "global": globals_[i]}
            for i, name in enumerate(names)}


def validate_asset(raw: bytes, manifest: dict) -> dict:
    glb = Glb(raw)
    graph = node_graph(glb)
    skins = glb.array("skins")
    require(len(skins) == 1, "exactly one skin required")
    skin = skins[0]
    joints = skin.get("joints")
    require(isinstance(joints, list) and all(type(index) is int for index in joints)
            and len(joints) == 15 and len(set(joints)) == 15,
            "skin must contain 15 unique joints")
    nodes = glb.doc["nodes"]
    for index in joints:
        index = integer(index, "skin joint")
        require(index < len(nodes), "skin joint index out of range")
    joint_names = [nodes[i]["name"] for i in joints]
    require(set(joint_names) == EXPECTED_JOINTS, "joint names changed")
    ibm = glb.accessor(skin.get("inverseBindMatrices"), "skin.inverseBindMatrices")
    require(ibm.kind == "MAT4" and ibm.component_type == 5126 and len(ibm.values) == 15
            and "byteStride" not in ibm.view and ibm.view.get("target") is None,
            "inverse binds require 15 tightly packed float MAT4 matrices")
    binds = dict(zip(joint_names, ibm.values))
    for name, matrix in binds.items():
        affine(matrix, name + " inverse bind")
    if "skeleton" in skin:
        index = integer(skin["skeleton"], "skin.skeleton")
        require(index < len(nodes), "invalid skeleton node")
        ancestor = nodes[index]["name"]
        for name in joint_names:
            path = set()
            while name is not None:
                path.add(name)
                name = graph[name]["parent"]
            require(ancestor in path, "skeleton node is not common joint ancestor")
    matrices = [matmul(graph[name]["global"], binds[name]) for name in joint_names]
    meshes = glb.array("meshes")
    require(len(meshes) == 1 and not meshes[0].get("weights"), "exactly one non-morph mesh required")
    instances = [node for node in nodes if "mesh" in node or "skin" in node]
    require(len(instances) == 1 and type(instances[0].get("mesh")) is int
            and type(instances[0].get("skin")) is int
            and instances[0]["mesh"] == 0 and instances[0]["skin"] == 0,
            "exactly one mesh instance bound to the retained skin required")
    require(not instances[0].get("weights"), "node morph weights unsupported")
    materials = glb.array("materials")
    require(len(materials) == 2, "exactly two materials required")
    material_names = [m.get("name") for m in materials]
    require(all(isinstance(name, str) and name for name in material_names)
            and len(set(material_names)) == 2, "unique material names required")
    require(sum("coat" in name for name in material_names) == 1, "exactly one coat-name shader route required")
    for material in materials:
        require(material.get("alphaMode", "OPAQUE") == "OPAQUE", "materials must remain OPAQUE")
    primitives = meshes[0].get("primitives")
    require(isinstance(primitives, list) and len(primitives) == 2, "exactly two mesh surfaces required")
    feet: dict[str, dict] = {name: {"raw": set(), "model": set(), "vertices": 0} for name in FEET}
    sole = manifest.get("sole_rest")
    require(isinstance(sole, dict) and set(sole) == set(FEET), "four sole anchors required")
    soles = {name: vector(sole[name], 3, "sole_rest." + name) for name in FEET}
    require(all(point[1] == .003 for point in soles.values()), "sole anchor y must remain .003m")
    muzzle = vector(manifest.get("muzzle_rest"), 3, "muzzle_rest")
    muzzle_report = None
    surfaces = []
    minimum_model_y = math.inf
    required = {"POSITION", "NORMAL", "COLOR_0", "JOINTS_0", "WEIGHTS_0"}
    for surface, primitive in enumerate(primitives):
        require(isinstance(primitive, dict), "invalid primitive")
        require(primitive.get("mode", 4) == 4 and not primitive.get("targets"),
                "surfaces must be indexed TRIANGLES without morph targets")
        material_index = integer(primitive.get("material"), "primitive.material")
        require(material_index < 2, "invalid material index")
        material_name = material_names[material_index]
        attributes = primitive.get("attributes")
        require(isinstance(attributes, dict) and required <= attributes.keys(), "missing required vertex attributes")
        require(set(attributes) <= required | {"TEXCOORD_0", "TANGENT"},
                "unexpected attributes or more than four joint influences")
        decoded = {name: glb.accessor(index, "attribute " + name) for name, index in attributes.items()}
        count = len(decoded["POSITION"].values)
        for name, accessor in decoded.items():
            require(len(accessor.values) == count, "vertex attribute counts differ")
            require(accessor.offset % 4 == 0 and accessor.stride % 4 == 0
                    and accessor.view.get("target") in (None, 34962), f"{name}: invalid vertex alignment/target")
        for name in ("POSITION", "NORMAL"):
            a = decoded[name]
            require(a.kind == "VEC3" and a.component_type == 5126 and not a.normalized,
                    f"{name}: FLOAT VEC3 required")
        require({"min", "max"} <= decoded["POSITION"].spec.keys(), "POSITION bounds missing")
        for name in ("COLOR_0", "WEIGHTS_0", "TEXCOORD_0"):
            if name in decoded:
                a = decoded[name]
                valid_kind = {"COLOR_0": ("VEC3", "VEC4"), "WEIGHTS_0": ("VEC4",), "TEXCOORD_0": ("VEC2",)}[name]
                require(a.kind in valid_kind and (a.component_type == 5126 or
                        (a.component_type in (5121, 5123) and a.normalized)), f"{name}: invalid accessor format")
        a = decoded["JOINTS_0"]
        require(a.kind == "VEC4" and a.component_type in (5121, 5123) and not a.normalized,
                "JOINTS_0: unsigned non-normalized VEC4 required")
        if "TANGENT" in decoded:
            a = decoded["TANGENT"]
            require(a.kind == "VEC4" and a.component_type == 5126 and not a.normalized,
                    "TANGENT: FLOAT VEC4 required")
            require(all(abs(sum(x*x for x in row[:3]) - 1) <= NORMAL_LENGTH_EPSILON
                        and row[3] in (-1, 1) for row in a.values), "invalid tangent")
        normal_error = max(abs(math.sqrt(sum(x*x for x in row)) - 1) for row in decoded["NORMAL"].values)
        require(normal_error <= NORMAL_LENGTH_EPSILON, "non-unit normals")
        colors = decoded["COLOR_0"].values
        if decoded["COLOR_0"].kind == "VEC4":
            require(all(0 <= row[3] <= 1 for row in colors), "author color alpha outside [0,1]")
        indices = glb.accessor(primitive.get("indices"), "primitive.indices")
        require(indices.kind == "SCALAR" and indices.component_type in (5121, 5123, 5125)
                and not indices.normalized and "byteStride" not in indices.view
                and indices.view.get("target") in (None, 34963), "invalid index accessor")
        require(len(indices.values) % 3 == 0, "triangle index count not divisible by three")
        restart = {5121: 255, 5123: 65535, 5125: 4294967295}[indices.component_type]
        require(all(0 <= row[0] < count and row[0] != restart for row in indices.values), "index out of range/restart")
        referenced = {row[0] for row in indices.values}
        weight_error = 0.0
        influence_max = 0
        model_positions = [None] * count
        head_weights = [0.0] * count
        for i, (position, joints_row, weights) in enumerate(zip(decoded["POSITION"].values,
                                                               decoded["JOINTS_0"].values,
                                                               decoded["WEIGHTS_0"].values)):
            require(all(0 <= joint < 15 for joint in joints_row), "joint index out of skin range")
            require(all(0 <= weight <= 1 for weight in weights), "negative/out-of-range skin weight")
            active = [(joint, weight) for joint, weight in zip(joints_row, weights) if weight != 0]
            require(1 <= len(active) <= 4 and len({joint for joint, _ in active}) == len(active),
                    "invalid/duplicate weighted joint influences")
            error = abs(sum(weights) - 1)
            require(error <= 2e-7 * len(active), "skin weights do not sum to one")
            weight_error = max(weight_error, error)
            influence_max = max(influence_max, len(active))
            if i not in referenced:
                continue  # Unreferenced vertices cannot prove visible bearing geometry.
            posed = [transform(matrices[joint], position) for joint, _ in active]
            model = tuple(sum(point[axis] * active[k][1] for k, point in enumerate(posed)) for axis in range(3))
            require(all(math.isfinite(x) for x in model), "non-finite evaluated rest position")
            model_positions[i] = model
            head_weights[i] = sum(weight for joint, weight in active if joint_names[joint] == "head")
            minimum_model_y = min(minimum_model_y, model[1])
            require(model[1] >= .003 - MODEL_PLANE_EPSILON_M, "indexed geometry below retained bearing plane")
            if abs(model[1] - .003) <= MODEL_PLANE_EPSILON_M:
                matches = [foot for foot, center in soles.items()
                           if (model[0]-center[0])**2 + (model[2]-center[2])**2 < .14**2]
                require(len(matches) == 1, "bearing vertex outside a unique retained hoof")
                foot = matches[0]
                require(len(active) == 1 and active[0][1] == 1.0
                        and joint_names[active[0][0]] == foot + "_lower", f"{foot}: bearing weight must be lower bone 1.0")
                require("coat" not in material_name, f"{foot}: bearing geometry moved to coat shader route")
                feet[foot]["raw"].add(position)
                feet[foot]["model"].add(model)
                feet[foot]["vertices"] += 1
        if "coat" in material_name:
            muzzle_report = muzzle_distance_report(muzzle, model_positions, head_weights, indices.values, material_name)
        surfaces.append({"material": material_name, "route": "coat" if "coat" in material_name else "details",
                         "alpha_mode": materials[material_index].get("alphaMode", "OPAQUE"),
                         "vertices": count, "indexed_vertices": len(referenced),
                         "triangles": len(indices.values) // 3,
                         "normal_length_max_error": normal_error, "weight_sum_max_error": weight_error,
                         "max_influences": influence_max, "color_type": decoded["COLOR_0"].kind,
                         "color_rgb_min": min(min(row[:3]) for row in colors),
                         "color_rgb_max": max(max(row[:3]) for row in colors),
                         "color_rgb_components_outside_0_1": sum(x < 0 or x > 1 for row in colors for x in row[:3]),
                         "color_alpha_min": min(row[3] if len(row) == 4 else 1 for row in colors),
                         "color_alpha_max": max(row[3] if len(row) == 4 else 1 for row in colors)})
    require({row["material"] for row in surfaces} == set(material_names), "each named material must own one surface")
    triangles = sum(row["triangles"] for row in surfaces)
    require(triangles <= MAX_TRIANGLES, f"triangle budget exceeded: {triangles} > {MAX_TRIANGLES}")
    require(manifest.get("sha256") == digest(raw) and manifest.get("bytes") == len(raw), "manifest asset SHA/byte count mismatch")
    require(manifest.get("triangles") == triangles and manifest.get("material_surfaces") == 2,
            "manifest triangle/surface count mismatch")
    require(isinstance(manifest.get("bones"), list) and all(isinstance(name, str) for name in manifest["bones"])
            and len(manifest["bones"]) == 15
            and set(manifest["bones"]) == EXPECTED_JOINTS, "manifest bone names mismatch")
    for foot, values in feet.items():
        require(len(values["raw"]) == 16 and len(values["model"]) == 16,
                f"{foot}: expected 16 unique indexed bearing vertices, found {len(values['raw'])}")
        values["raw"] = sorted(values["raw"])
        values["model"] = sorted(values["model"])
        values["max_model_plane_error_m"] = max(abs(point[1]-.003) for point in values["model"])
    return {"graph": graph, "binds": binds, "skin_name": skin.get("name"),
            "mesh_node": instances[0]["name"], "surfaces": sorted(surfaces, key=lambda row: row["material"]),
            "triangles": triangles, "feet": feet, "minimum_model_y": minimum_model_y,
            "muzzle_surface_report": muzzle_report}


def compare(candidate_raw: bytes, candidate_manifest: dict,
            reference_raw: bytes, reference_manifest: dict) -> dict:
    """Pure contract check. The production reference cannot be replaced silently."""
    require(digest(reference_raw) == REFERENCE_SHA256, "immutable reference GLB SHA mismatch")
    reference = validate_asset(reference_raw, reference_manifest)
    candidate = validate_asset(candidate_raw, candidate_manifest)
    require(set(candidate["graph"]) == set(reference["graph"]), "exported node names changed")
    for name, before in reference["graph"].items():
        after = candidate["graph"][name]
        for key in ("parent", "local", "global"):
            require(after[key] == before[key], f"{name}: {key} transform/hierarchy changed")
    require(candidate["binds"] == reference["binds"], "named inverse bind matrices changed")
    require(candidate["skin_name"] == reference["skin_name"] and candidate["mesh_node"] == reference["mesh_node"],
            "skin or mesh-instance identity changed")
    require([row["material"] for row in candidate["surfaces"]] == [row["material"] for row in reference["surfaces"]],
            "material names/shader routing changed")
    for key in ("bones", "forward", "sole_rest", "muzzle_rest"):
        require(candidate_manifest.get(key) == reference_manifest.get(key), f"manifest {key} changed")
    for foot in FEET:
        for key in ("raw", "model"):
            require(candidate["feet"][foot][key] == reference["feet"][foot][key],
                    f"{foot}: exported {key} bearing vertices changed")
    return {"passed": True, "triangles": candidate["triangles"], "bytes": len(candidate_raw),
            "asset_sha256": digest(candidate_raw), "reference_sha256": digest(reference_raw),
            "surfaces": candidate["surfaces"], "reference_surfaces": reference["surfaces"],
            "bones": {name: {"parent": candidate["graph"][name]["parent"],
                              "local_matrix": candidate["graph"][name]["local"],
                              "global_matrix": candidate["graph"][name]["global"],
                              "inverse_bind_matrix": candidate["binds"][name]} for name in sorted(EXPECTED_JOINTS)},
            "all_exported_nodes": sorted(candidate["graph"]),
            "bearing_geometry": candidate["feet"], "minimum_rest_model_y_m": candidate["minimum_model_y"],
            "muzzle_surface_report": {"reference": reference["muzzle_surface_report"],
                                      "candidate": candidate["muzzle_surface_report"]},
            "manifest_anchors": {key: candidate_manifest[key] for key in ("forward", "sole_rest", "muzzle_rest")},
            "equality": {"named_local_and_global_matrices": "exact decoded numeric equality; zero change tolerance",
                         "named_inverse_binds": "exact decoded float32 equality",
                         "bearing_positions": "exact decoded float32 positions and exact evaluated rest positions",
                         "manifest_anchors": "exact JSON numeric equality"},
            "tolerances": {"bearing_plane_m": MODEL_PLANE_EPSILON_M,
                           "normal_length": NORMAL_LENGTH_EPSILON,
                           "weight_sum": "2e-7 times nonzero influence count"},
            "limitations": [
                "Strict project export profile, not a general Khronos conformance validator; unsupported features fail closed.",
                "RGB values are checked for finiteness and reported, not silently clamped; the immutable reference already exceeds 1.0.",
                "OPAQUE material mode preserves scalar color-alpha author tags; this does not inspect external shaders.",
                "Checks indexed exported vertices and CPU rest skinning, not Godot import, dynamic animation, raster pixels or shadow contact.",
                "An unchanged bearing contract does not prove the quality of new anatomy, materials or silhouette.",
            ]}


def load_reference(repo: Path = ROOT) -> tuple[bytes, bytes]:
    def blob(path: str) -> bytes:
        try:
            return subprocess.run(["git", "show", f"{REFERENCE_COMMIT}:{path}"], cwd=repo,
                                  check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout
        except subprocess.CalledProcessError as exc:
            raise ContractError(f"cannot read immutable reference {path}: {exc.stderr.decode(errors='replace').strip()}") from exc
    raw, manifest = blob(ASSET_PATH), blob(MANIFEST_PATH)
    require(digest(raw) == REFERENCE_SHA256, "git reference GLB SHA mismatch")
    return raw, manifest


def write_receipt(path: Path, receipt: dict) -> None:
    """Atomic publication; no partial report can be mistaken for acceptance."""
    encoded = (json.dumps(receipt, indent=2, sort_keys=True, allow_nan=False) + "\n").encode("utf-8")
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="wb", dir=path.parent, prefix=path.name + ".", suffix=".part", delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(encoded)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, default=ROOT / ASSET_PATH)
    parser.add_argument("--manifest", type=Path, default=ROOT / MANIFEST_PATH)
    parser.add_argument("--receipt", type=Path, help="atomically write the complete source-bound JSON receipt")
    args = parser.parse_args(argv)
    receipt: dict[str, Any] = {"schema": "orom.fauna.mesh-contract.v1", "passed": False,
        "created_utc": datetime.now(timezone.utc).isoformat(),
        "validator": {"path": str(Path(__file__).resolve()), "sha256": digest(Path(__file__).read_bytes())},
        "invocation": {"python_executable": sys.executable, "argv": sys.argv if argv is None else argv},
        "reference": {"commit": REFERENCE_COMMIT, "asset": ASSET_PATH, "sha256": REFERENCE_SHA256},
        "candidate": {"asset": str(args.candidate.resolve()), "manifest": str(args.manifest.resolve())}}
    try:
        raw, manifest_raw = args.candidate.read_bytes(), args.manifest.read_bytes()
        reference_raw, reference_manifest_raw = load_reference()
        receipt["candidate"].update({"bytes": len(raw), "sha256": digest(raw), "manifest_sha256": digest(manifest_raw)})
        receipt["reference"]["manifest_sha256"] = digest(reference_manifest_raw)
        receipt.update(compare(raw, strict_json(manifest_raw, "candidate manifest"),
                               reference_raw, strict_json(reference_manifest_raw, "reference manifest")))
    except (ContractError, OSError, struct.error, RecursionError) as exc:
        receipt["error"] = str(exc)
    if args.receipt:
        try:
            write_receipt(args.receipt, receipt)
        except OSError as exc:
            print(f"FAUNA_MESH_CONTRACT_FAIL receipt write: {exc}", file=sys.stderr)
            return 1
    if receipt["passed"]:
        print(f"FAUNA_MESH_CONTRACT_OK triangles={receipt['triangles']} bytes={receipt['bytes']} "
              f"bones=15 surfaces=2 bearing_vertices=16x4 sha256={receipt['asset_sha256']}")
        return 0
    print(f"FAUNA_MESH_CONTRACT_FAIL {receipt.get('error', 'unknown failure')}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
