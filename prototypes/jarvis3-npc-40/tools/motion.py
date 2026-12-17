#!/usr/bin/env python3
"""Original in-place breathing and walk loops for the OROM 24-joint Y-up +Z-forward rig."""
from __future__ import annotations

import argparse
import json
import math
import struct
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation

from character_audit import Asset, require, sha256


def unit(v):
    length = np.linalg.norm(v)
    require(length > 1e-9, "zero-length axis")
    return v / length


def swing(source, goal):
    a, b = unit(source), unit(goal)
    return Rotation.from_quat(np.r_[np.cross(a, b), 1 + a @ b]).as_matrix()


def frame(axis, guide):
    x = unit(axis)
    z = unit(np.cross(x, guide))
    return np.column_stack((x, np.cross(z, x), z))


def rot(x=0., y=0., z=0.):
    return Rotation.from_euler("xyz", [x, y, z], degrees=True).as_matrix()


def knee_position(start, target, upper, lower, pole):
    line = target - start
    n = np.linalg.norm(line)
    require(abs(upper-lower) < n < upper + lower, "leg target outside reach")
    axis = line/n
    tangent = unit(pole - (pole @ axis)*axis)
    reach = (n*n + upper*upper - lower*lower)/(2*n)
    return start + axis*reach + tangent*math.sqrt(max(0., upper*upper - reach*reach))


# At source height, #90 targets 65 mm ankle height with a local [100,63,0] mm sole probe.
# Rotate the two leaf bind frames so that this marker falls on the shoe's ground plane.
PIVOT = .065
TILT = math.acos(PIVOT / math.hypot(.100, .063)) - math.atan2(.063, .100)
C, S = math.cos(TILT), math.sin(TILT)
FOOT_AXES = np.array([[0., 0., -1.], [-C, S, 0.], [S, C, 0.]])
STRIDE = 1.26
WALK_SPEED = 1.4


class Actor:
    def __init__(self, doc):
        require(len(doc["skins"]) == 1, "expected one skin")
        self.joints = doc["skins"][0]["joints"]
        self.names, self.parent, self.offset, self.rest = {}, {}, {}, {}
        parent = {child: i for i, node in enumerate(doc["nodes"]) for child in node.get("children", [])}
        for i in self.joints:
            n = doc["nodes"][i]
            key = n["name"].removeprefix("Bip01 ")
            require(key not in self.names and "matrix" not in n and
                    n.get("rotation", [0, 0, 0, 1]) == [0, 0, 0, 1] and
                    n.get("scale", [1, 1, 1]) == [1, 1, 1], "expected unique translation-only rest bones")
            self.names[key] = i
            self.parent[key] = doc["nodes"][parent[i]]["name"].removeprefix("Bip01 ") if i in parent else None
            self.offset[key] = np.array(n.get("translation", [0., 0., 0.]), float)
            self.rest[key] = self.offset[key] + (self.rest[self.parent[key]] if i in parent else 0)
        require(self.parent["Bip01"] is None and self.parent["Pelvis"] == "Bip01"
                and np.linalg.norm(self.rest["Bip01"]) < 1e-5, "nonstandard root")
        self.scale = self.rest["Pelvis"][1] / .9343
        self.identity = np.eye(3)
        for name in ("L Foot", "R Foot"):
            i = self.names[name]
            require(not doc["nodes"][i].get("children"), "expected leaf ankle")
            self.offset[name][1] += PIVOT - self.rest[name][1]
            self.rest[name][1] = PIVOT

    def adjust_bind(self, d, binary):
        """Only the leaf ankle frame changes. Rebuild its inverse so rest vertices do not move."""
        ac = d["accessors"][d["skins"][0]["inverseBindMatrices"]]
        view = d["bufferViews"][ac["bufferView"]]
        require(ac["type"] == "MAT4" and ac["componentType"] == 5126 and not ac.get("sparse")
                and view["buffer"] == 0 and "byteStride" not in view, "expected packed inverse binds")
        for name in ("L Foot", "R Foot"):
            i = self.names[name]
            d["nodes"][i].update(translation=self.offset[name].tolist(),
                                 rotation=Rotation.from_matrix(FOOT_AXES).as_quat().tolist())
            pos = ac.get("byteOffset", 0) + view.get("byteOffset", 0) + 64*self.joints.index(i)
            inv = np.eye(4)
            inv[:3, :3] = FOOT_AXES.T
            inv[:3, 3] = -FOOT_AXES.T @ self.rest[name]
            struct.pack_into("<16f", binary, pos, *inv.T.ravel())

    def pose(self, phase, walk):
        """Analytic stance lock in the moving frame; no root travel in the exported clip."""
        a, s = phase*math.tau, self.scale
        local, world, origin = {}, {}, {}

        def set_bone(name, mat, *, absolute=False, translation=None):
            parent = self.parent[name]
            base = world.get(parent, self.identity)
            pivot = origin.get(parent, np.zeros(3))
            world[name] = mat if absolute else base @ mat
            local[name] = base.T @ mat if absolute else mat
            origin[name] = pivot + base @ (self.offset[name] if translation is None else translation)

        def aim(name, child, goal):
            base = world[self.parent[name]]
            set_bone(name, swing(base @ self.offset[child], goal) @ base, absolute=True)

        breathe = math.sin(a)
        if walk:
            weight, bounce = math.sin(a - .18), math.cos(2*a - .45)
            turn = -4.2 * math.cos(a - .14)
            pelvis = self.offset["Pelvis"] + s*np.array([.023*weight, -.044 - .024*bounce, .004*math.sin(2*a)])
            pelvis_rot = rot(1.7, turn, 2.2*weight)
        else:
            weight = math.sin(a - .44)
            turn = .8*weight
            pelvis = self.offset["Pelvis"] + s*np.array([.010*weight, -.006+.0016*breathe, .002*math.cos(a)])
            pelvis_rot = rot(0., turn, .75*weight)

        ankles = {}
        for side, sign in (("L ", 1), ("R ", -1)):
            foot, shin, thigh = side+"Foot", side+"Calf", side+"Thigh"
            goal = self.rest[foot].copy()
            pitch = 0.
            if walk:
                t = (phase + (0. if sign == 1 else .5)) % 1
                u = max(0., (t-.54)/.46)
                lift = math.sin(math.pi*u)**2
                # C1 Hermite recovery joins the constant-speed stance on both ends.
                goal[2] = self.rest[thigh][2] + s*STRIDE*(.27 - t + (3 - 2*u)*u*u)
                goal[0] = sign * s*(.077 + .010*lift)
                goal[1] += s*.105*lift
                pitch = 22*lift*(1-1.6*u)
            else:
                goal[0] = sign * s*.125
                goal[2] += sign * s*.026
            ankles[side] = (goal, pitch)
            # Shorten the vertical hip-to-ankle distance as required by each fitted actor.
            hip = pelvis + pelvis_rot @ self.offset[thigh]
            limit = np.linalg.norm(self.offset[shin]) + np.linalg.norm(self.offset[foot]) - .003*s
            horizontal = np.linalg.norm((hip-goal)[[0, 2]])
            require(limit > horizontal, "incompatible leg proportions")
            pelvis[1] += min(0., goal[1] + math.sqrt(limit*limit-horizontal*horizontal) - hip[1])

        set_bone("Bip01", self.identity)
        set_bone("Pelvis", pelvis_rot, translation=pelvis)
        if walk:
            set_bone("Spine", rot(1., -.56*turn, -1.3*weight))
            set_bone("Spine1", rot(1., -.73*turn, -1.0*weight))
            set_bone("Spine2", rot(-1., -.50*turn, -.50*weight))
            set_bone("Neck", rot(-.8, .29*turn, .22*weight))
            set_bone("Head", rot(-.8+.55*math.cos(2*a), .45*turn, .24*weight))
        else:
            set_bone("Spine", rot(-.30*breathe, -.50*turn, -.48*weight))
            set_bone("Spine1", rot(-.40*breathe, -.38*turn, -.44*weight))
            set_bone("Spine2", rot(-.30*breathe, -.26*turn, -.20*weight))
            set_bone("Neck", rot(.42*breathe, .55*turn, .22*weight))
            set_bone("Head", rot(.70*breathe+.30*math.cos(2*a), 2.5*math.sin(a+.45), .45*weight))

        for side, sign in (("L ", 1), ("R ", -1)):
            foot, shin, thigh = side+"Foot", side+"Calf", side+"Thigh"
            target, pitch = ankles[side]
            hip = origin["Pelvis"] + world["Pelvis"] @ self.offset[thigh]
            knee = knee_position(hip, target, np.linalg.norm(self.offset[shin]),
                                 np.linalg.norm(self.offset[foot]), np.array([sign*.08, 0., 1.]))
            aim(thigh, shin, knee - hip)
            aim(shin, foot, target-knee)
            set_bone(foot, rot(pitch, sign*(2 if walk else 5)) @ FOOT_AXES, absolute=True)
            require(np.linalg.norm(origin[foot] - target) < 1e-6, "IK target mismatch")

            shoulder, upper, lower, hand = [side+x for x in ("Clavicle", "UpperArm", "Forearm", "Hand")]
            stroke = -sign*.31*math.cos(a-.22) if walk else sign*.018*math.sin(a-.23)
            shrug = -.4*sign*math.sin(a) if walk else .65*breathe
            set_bone(shoulder, rot(z=sign*shrug))
            aim(upper, lower, np.array([sign*.225, -1., -.110 + stroke]))
            aim(lower, hand, np.array([sign*.045, -1., .205 + 1.16*stroke]))
            # Match the long axis of the fingers and the radial (thumb) side.
            rest = frame(np.array([sign*.047, -.115, .126]), np.array([-sign*.055, .027, .057]))
            held = frame(np.array([sign*.035, -1., .15 + .97*stroke]), np.array([-sign*.16, .02, 1.]))
            set_bone(hand, held @ rest.T, absolute=True)
        return pelvis, local


def embed(src, dst):
    a = Asset(src)
    d = a.doc
    require(a.binary is not None and len(a.buffers) == 1 and not d.get("animations")
            and all("bufferView" in img for img in d.get("images", [])),
            "input must be a self-contained, unanimated GLB")
    require(Path(src).resolve() != Path(dst).resolve(), "choose a new output path")
    actor = Actor(d)
    binary = bytearray(a.buffers[0])
    actor.adjust_bind(d, binary)
    d["animations"] = []

    def accessor(data, tag):
        stream = np.ascontiguousarray(data, dtype="<f4")
        require(np.isfinite(stream).all(), "invalid animation stream")
        binary.extend(b"\0" * (-len(binary) % 4))
        d["bufferViews"].append(dict(buffer=0, byteOffset=len(binary), byteLength=stream.nbytes))
        binary.extend(stream.tobytes())
        ac = dict(bufferView=len(d["bufferViews"])-1, componentType=5126, count=len(stream), type=tag)
        if tag == "SCALAR":
            ac.update(min=[float(stream.min())], max=[float(stream.max())])
        d["accessors"].append(ac)
        return len(d["accessors"])-1

    for name, duration, steps in (("idle", 4.0, 24), ("walk", actor.scale*STRIDE/WALK_SPEED, 50)):
        frames = [actor.pose(k/steps, name == "walk") for k in range(steps)]
        frames.append(frames[0])
        anim = dict(name=name, samplers=[], channels=[])
        d["animations"].append(anim)
        times = accessor(np.linspace(0, duration, steps+1), "SCALAR")

        def track(bone, prop, values):
            tag = "VEC4" if prop == "rotation" else "VEC3"
            index = accessor(values, tag)
            anim["samplers"].append(dict(input=times, output=index, interpolation="LINEAR"))
            anim["channels"].append(dict(sampler=len(anim["samplers"])-1,
                                         target=dict(node=actor.names[bone], path=prop)))

        track("Pelvis", "translation", [p for p, _ in frames])
        for bone in frames[0][1]:
            if bone == "Bip01":
                continue
            quats = Rotation.from_matrix(np.stack([rotations[bone] for _, rotations in frames])).as_quat()
            for i in range(1, len(quats)):
                if quats[i] @ quats[i-1] < 0:
                    quats[i] *= -1
            require(np.allclose(quats[0], quats[-1]), "rotation seam")
            track(bone, "rotation", quats)

    d["buffers"][0]["byteLength"] = len(binary)
    binary.extend(b"\0" * (-len(binary) % 4))
    head = json.dumps(d, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    out = (struct.pack("<4sIII4s", b"glTF", 2, 28+len(head)+len(binary), len(head), b"JSON")
           + head + struct.pack("<I4s", len(binary), b"BIN\0") + binary)
    Path(dst).write_bytes(out)
    return {"bytes": len(out), "sha256": sha256(out), "walk_stride_m": actor.scale*STRIDE,
            "walk_cycle_s": actor.scale*STRIDE/WALK_SPEED, "synchronized_speed_m_s": WALK_SPEED}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    opt = parser.parse_args()
    print(json.dumps(embed(opt.input, opt.output), indent=2, sort_keys=True))
