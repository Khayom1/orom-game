#!/usr/bin/env python3
"""Read-only, deterministic skin/phone-grip analysis of the shipped Rocketbox GLB.

This evaluates the original glTF inverse binds and four actual weights. It is
an offline mathematical diagnostic, not an engine capture or visual acceptance.
The wrist and finger contact targets can be reconstructed without running the
upstream arm clip. A few selected skin vertices also carry forearm weights;
their static volume estimates therefore approximate, rather than replace, the
separately measured native animated-skin result.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

from fetch_character import load_glb, read_accessor

SOURCE16_PLAYER = Path(__file__).resolve().parents[1] / "qa/fixtures/source16/player.glb"
PLAYER_SHA256 = "9164a3a41b60a4abbf3f8777f07b953f721d250a26ff1de95cba00f5b4b8cb76"
ARMS_SHA256 = "7027587b9eb0dbf989b21aab5ae101ce45455adafd2341ac07d62af33ff721b8"
BASE_COMMIT = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
BASE_VISUAL_SHA256 = "0a4585ae6dd8bd9870335e0010fe179333fecc6f27c3161ca36355e49c1a9b83"
GRIP_OFFSET = np.array([.100, -.025, -.035], dtype=float)


def unit(value):
    value = np.asarray(value, dtype=float)
    length = np.linalg.norm(value)
    if length < 1e-12:
        raise ValueError("Undefined zero-length direction")
    return value / length


def axis_angle(axis, angle):
    x, y, z = unit(axis)
    cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + np.sin(angle) * cross + (1 - np.cos(angle)) * (cross @ cross)


def between(before, after):
    before, after = unit(before), unit(after)
    dot = np.clip(np.dot(before, after), -1.0, 1.0)
    cross = np.cross(before, after)
    if np.linalg.norm(cross) < 1e-10:
        if dot > 0:
            return np.eye(3)
        helper = [1, 0, 0] if abs(before[0]) < .9 else [0, 1, 0]
        return axis_angle(np.cross(before, helper), np.pi)
    return axis_angle(cross, np.arccos(dot))


def rotation(q):
    x, y, z, w = np.asarray(q, dtype=float) / np.linalg.norm(q)
    return np.array([[1 - 2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                     [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                     [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])


def node_matrix(node):
    if "matrix" in node:
        return np.asarray(node["matrix"], dtype=float).reshape(4, 4, order="F")
    result = np.eye(4)
    result[:3, :3] = rotation(node.get("rotation", [0, 0, 0, 1])) @ np.diag(node.get("scale", [1, 1, 1]))
    result[:3, 3] = node.get("translation", [0, 0, 0])
    return result


class HandAsset:
    def __init__(self, path, expected_sha256=PLAYER_SHA256):
        self.path = Path(path)
        self.sha256 = hashlib.sha256(self.path.read_bytes()).hexdigest()
        if self.sha256 != expected_sha256:
            raise ValueError("Expected the exact source16 player skin")
        self.doc, self.binary = load_glb(self.path)
        self.nodes = self.doc["nodes"]
        self.by_name = {row.get("name", ""): index for index, row in enumerate(self.nodes)}
        self.parents = {child: parent for parent, row in enumerate(self.nodes) for child in row.get("children", [])}
        self.rest_local = [node_matrix(row) for row in self.nodes]
        self.rest_global = [None] * len(self.nodes)

        def resolve(index):
            if self.rest_global[index] is None:
                self.rest_global[index] = (resolve(self.parents[index]) if index in self.parents else np.eye(4)) @ self.rest_local[index]
            return self.rest_global[index]

        for index in range(len(self.nodes)):
            resolve(index)
        self.hand = self.by_name["Bip01 R Hand"]
        self.primitives = []
        for node in self.nodes:
            if "mesh" not in node or "skin" not in node:
                continue
            skin = self.doc["skins"][node["skin"]]
            inverse = read_accessor(self.doc, self.binary, skin["inverseBindMatrices"])
            inverse = inverse.reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
            for primitive in self.doc["meshes"][node["mesh"]]["primitives"]:
                attributes = primitive["attributes"]
                if "JOINTS_0" not in attributes:
                    continue
                arrays = {name: read_accessor(self.doc, self.binary, index) for name, index in attributes.items()}
                bind_indices = arrays["JOINTS_0"].astype(int)
                nodes = np.asarray(skin["joints"])[bind_indices]
                names = [[self.nodes[index].get("name", "") for index in row] for row in nodes]
                weights = arrays["WEIGHTS_0"].astype(float)
                right = np.asarray([[name == "Bip01 R Hand" or name.startswith("Bip01 R Finger") for name in row] for row in names])
                thumb = np.asarray([[name.startswith("Bip01 R Finger0") for name in row] for row in names])
                palm = np.asarray([[name == "Bip01 R Hand" for name in row] for row in names])
                selected = (weights * right).sum(axis=1) > .8
                if not selected.any():
                    continue
                self.primitives.append({"positions": arrays["POSITION"].astype(float),
                                        "normals": arrays["NORMAL"].astype(float),
                                        "indices": read_accessor(self.doc, self.binary, primitive["indices"]).reshape(-1, 3).astype(int),
                                        "weights": weights, "nodes": nodes, "inverse": inverse[bind_indices],
                                        "selected": selected, "thumb_weight": (weights * thumb).sum(axis=1),
                                        "palm_weight": (weights * palm).sum(axis=1),
                                        "labels": [row[int(weights[i].argmax())] for i, row in enumerate(names)]})

    def phone_pose(self, thumb_pole=(1, 0, -.45), thumb_target=(.044, -.018, -.012), minimal_thumb=False):
        wrist = np.eye(4)
        wrist[:3, :3] = np.array([[-1., 0, 0], [0, 0, 1], [0, 1, 0]])
        wrist[:3, 3] = GRIP_OFFSET
        world = wrist @ np.linalg.inv(self.rest_global[self.hand])
        poses = [world @ row for row in self.rest_global]
        local = [row.copy() for row in self.rest_local]

        def set_global(index, value):
            poses[index] = value
            if index in self.parents:
                local[index] = np.linalg.inv(poses[self.parents[index]]) @ value

            def update(parent):
                for child in self.nodes[parent].get("children", []):
                    poses[child] = poses[parent] @ local[child]
                    update(child)
            update(index)

        for digit in range(5):
            for joint in range(3):
                name = "Bip01 R Finger%d%s" % (digit, "" if joint == 0 else str(joint))
                index = self.by_name[name]
                angle = ([.36, .55, .42] if digit == 0 else [.60, 1.10, .72])[joint] * .28
                local[index][:3, :3] = self.rest_local[index][:3, :3] @ axis_angle([0, 0, 1], angle)
                set_global(index, poses[self.parents[index]] @ local[index])

        def place(digit, target, pole, desired):
            ids = [self.by_name["Bip01 R Finger%d%s" % (digit, "" if j == 0 else str(j))] for j in range(3)]
            base, middle, tip = [poses[i].copy() for i in ids]
            a, b, c = (row[:3, 3] for row in (base, middle, tip))
            first, second = np.linalg.norm(b-a), np.linalg.norm(c-b)
            target = np.asarray(target)
            direction = unit(target-a)
            distance = np.clip(np.linalg.norm(target-a), abs(first-second)+.0005, first+second-.0005)
            pole = np.asarray(pole)
            perpendicular = unit(pole-direction*np.dot(pole, direction))
            along = (first*first-second*second+distance*distance)/(2*distance)
            bend = a+direction*along+perpendicular*np.sqrt(max(first*first-along*along, 0))
            base[:3, :3] = between(b-a, bend-a) @ base[:3, :3]
            set_global(ids[0], base)
            middle, tip = [poses[i].copy() for i in ids[1:]]
            middle[:3, :3] = between(tip[:3, 3]-middle[:3, 3], target-middle[:3, 3]) @ middle[:3, :3]
            set_global(ids[1], middle)
            tip = poses[ids[2]].copy()
            tip[:3, :3] = between(tip[:3, 0], desired) @ tip[:3, :3]
            set_global(ids[2], tip)

        for digit in range(1, 5):
            base = poses[self.by_name["Bip01 R Finger%d" % digit]][:3, 3]
            place(digit, [-.027, np.clip(base[1], -.066, .056), -.011], [0, 0, -1], [-1, 0, 0])
        if minimal_thumb:
            base = poses[self.by_name["Bip01 R Finger0"]][:3, 3]
            middle = poses[self.by_name["Bip01 R Finger01"]][:3, 3]
            thumb_pole = middle-base
        place(0, thumb_target, thumb_pole, [0, -1, 0])
        return poses

    def evaluate(self, poses):
        batches = []
        poses = np.asarray(poses)
        for primitive in self.primitives:
            matrices = poses[primitive["nodes"]] @ primitive["inverse"]
            points = np.c_[primitive["positions"], np.ones(len(primitive["positions"]))]
            blended = (matrices * primitive["weights"][:, :, None, None]).sum(axis=1)
            positions = np.einsum("nij,nj->ni", blended, points)[:, :3]
            batches.append({**primitive, "posed": positions, "blended": blended})
        return batches

    def metrics(self, poses):
        rows = self.evaluate(poses)
        contacts = {}
        intrusions = 0
        deep_intrusions = 0
        maximum_penetration = 0.0
        thumb_top = -float("inf")
        singular_values = []
        volumes = []
        folded = 0
        selected_count = 0
        for row in rows:
            selected = row["selected"]
            selected_count += int(selected.sum())
            points = row["posed"]
            excess = np.abs(points)-[.039, .08085, .0041]
            distances = np.linalg.norm(np.maximum(excess, 0), axis=1)
            signed = np.max(excess, axis=1)
            deep_intrusions += int((selected & (signed < -.0015)).sum())
            maximum_penetration = max(maximum_penetration, -float(signed[selected].min()))
            intrusions += int((selected & (np.abs(points[:, 0]) < .03475) & (np.abs(points[:, 1]) < .07475) & (points[:, 2] > .0043)).sum())
            for digit in range(5):
                label = "Bip01 R Finger%d" % digit
                mask = selected & np.asarray([name.startswith(label) for name in row["labels"]])
                if mask.any():
                    contacts[label] = min(contacts.get(label, float("inf")), float(distances[mask].min()))
                    if digit == 0:
                        thumb_top = max(thumb_top, float(points[mask, 1].max()))
            thenar = selected & (row["thumb_weight"] > .05) & (row["palm_weight"] > .05)
            rest_matrices = np.asarray(self.rest_global)[row["nodes"]] @ row["inverse"]
            rest_blended = (rest_matrices * row["weights"][:, :, None, None]).sum(axis=1)
            relative = row["blended"][thenar, :3, :3] @ np.linalg.inv(rest_blended[thenar, :3, :3])
            singular_values.extend(np.linalg.svd(relative, compute_uv=False)[:, -1].tolist())
            volumes.extend(np.linalg.det(relative).tolist())
            ids = row["indices"]
            face_mask = selected[ids].all(axis=1) & thenar[ids].any(axis=1)
            faces = points[ids[face_mask]]
            cross = np.cross(faces[:, 1]-faces[:, 0], faces[:, 2]-faces[:, 0])
            norms = np.einsum("nij,nj->ni", row["blended"][:, :3, :3], row["normals"])
            expected = norms[ids[face_mask]].mean(axis=1)
            folded += int((np.einsum("ij,ij->i", cross, expected) < 0).sum())
        ids = [self.by_name["Bip01 R Finger0"+suffix] for suffix in ("", "1", "2")]
        points = [poses[index][:3, 3] for index in ids]
        first, second = points[1]-points[0], points[2]-points[1]
        wrist = poses[self.hand]
        base_relative = np.linalg.inv(wrist[:3, :3]) @ poses[ids[0]][:3, :3]
        rest = self.rest_local[ids[0]][:3, :3]
        relative = np.linalg.inv(rest) @ base_relative
        return {"selected_vertices": selected_count, "digits_m": contacts, "screen_intrusions": intrusions,
                "deep_case_intrusions": deep_intrusions, "maximum_case_penetration_m": maximum_penetration,
                "thumb_top_handset_y": thumb_top,
                "thumb_joints_handset_m": [point.tolist() for point in points],
                "thumb_middle_bend_degrees": float(np.degrees(np.arccos(np.clip(np.dot(unit(first), unit(second)), -1, 1)))),
                "thumb_root_rest_change_degrees": float(np.degrees(np.arccos(np.clip((np.trace(relative)-1)/2, -1, 1)))),
                "thenar_blended_vertices": len(singular_values), "thenar_minimum_linear_scale": min(singular_values),
                "thenar_mean_minimum_linear_scale": float(np.mean(singular_values)),
                "thenar_minimum_volume_ratio": min(volumes), "thenar_mean_volume_ratio": float(np.mean(volumes)),
                "thenar_faces_against_blended_normal": folded}


def compare_original_ci(path, measured):
    """Bind the mathematical reconstruction to the separately retained CI rows."""
    path = Path(path)
    report = json.loads(path.read_text())
    if not (report.get("passed") is True and report.get("source_unchanged") is True
            and report.get("renderer") == "mobile"
            and report.get("asset_hashes", {}).get("assets/characters/player.glb") == PLAYER_SHA256
            and report.get("source_hashes", {}).get("game/character_visual.gd") == BASE_VISUAL_SHA256):
        raise ValueError("Original CI observation does not bind the expected source16 skin/pose")
    rows = report.get("samples", [])
    if len(rows) != 4:
        raise ValueError("Expected all four original Mobile contact observations")
    maximum_gap = 0.0
    maximum_bend = 0.0
    for row in rows:
        if row["skin"]["vertices"] != measured["selected_vertices"]:
            raise ValueError("Analytical skin selection differs from actual original CI")
        for name, value in measured["digits_m"].items():
            maximum_gap = max(maximum_gap, abs(row["skin"]["digits"][name] - value))
        maximum_bend = max(maximum_bend, abs(row["middle_joint_bend_degrees"] - measured["thumb_middle_bend_degrees"]))
    if maximum_gap > .00003 or maximum_bend > .5:
        raise ValueError("Offline reconstruction does not reproduce original native contact observations")
    return {"report_sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "samples": 4,
            "maximum_contact_difference_m": maximum_gap,
            "maximum_bend_difference_degrees": maximum_bend,
            "scope": "Small actual wrist/skin numerical variation retained; this is NOT a new engine run"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--asset", type=Path, default=SOURCE16_PLAYER)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--ci-report", type=Path, help="Optional untouched original phone-close-after.json")
    args = parser.parse_args()
    asset = HandAsset(args.asset)
    root = Path(__file__).resolve().parents[1]
    result = {"base_commit": BASE_COMMIT, "candidate_published": False,
              "source16_asset_sha256": asset.sha256,
              "source_hashes": {name: hashlib.sha256((root/name).read_bytes()).hexdigest()
                                for name in ["game/character_visual.gd", "tools/hand_quality_analyze.py", "tools/fetch_character.py"]},
              "scope": "Offline exact-GLB linear-skinning diagnostic; no engine/visual acceptance",
              "original": asset.metrics(asset.phone_pose()),
              "minimal_root_candidate": asset.metrics(asset.phone_pose(minimal_thumb=True))}
    if args.ci_report:
        result["original_ci_comparison"] = compare_original_ci(args.ci_report, result["original"])
    payload = json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False)+"\n"
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(payload)
    print(payload)


if __name__ == "__main__":
    main()
