"""Offline synthetic fixtures; none is a character asset or visual proof."""
import contextlib
import io
import json
import struct
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from character_audit import Asset, audit, main
from compare_lods import distances, point_triangle_sq
from motion import embed
from verify_motion import evaluate


class Fixture:
    def __init__(self):
        self.bin = bytearray()
        self.doc = d = dict(asset={"version": "2.0"}, scene=0, scenes=[{"nodes": [0]}],
                            buffers=[{}], bufferViews=[], accessors=[], nodes=[], meshes=[], skins=[])
        self.joints = {}

        def bone(key, parent, xyz):
            i = len(d["nodes"])
            xyz = np.array(xyz)
            self.joints[key] = i, xyz
            offset = xyz
            if parent:
                p, start = self.joints[parent]
                d["nodes"][p].setdefault("children", []).append(i)
                offset = xyz - start
            d["nodes"].append({"name": "Bip01" + (" " + key if key else ""), "translation": offset.tolist()})

        bone("", None, (0., 0., 0.))
        bone("Pelvis", None, (0., .9343, -.03))
        d["nodes"][0]["children"] = [1]
        for key, parent, y in (("Spine", "Pelvis", .95), ("Spine1", "Spine", 1.1),
                               ("Spine2", "Spine1", 1.3), ("Neck", "Spine2", 1.50),
                               ("Head", "Neck", 1.6), ("Jaw", "Head", 1.58)):
            bone(key, parent, (0., y, 0.))
        vertices, indices = [], []
        for side, sign in (("L ", 1), ("R ", -1)):
            bone(side+"Eye", "Head", (.03*sign, 1.63, .12))
            bone(side+"Clavicle", "Spine2", (.03*sign, 1.42, 0.))
            bone(side+"UpperArm", side+"Clavicle", (.18*sign, 1.39, 0.))
            bone(side+"Forearm", side+"UpperArm", (.34*sign, 1.2, 0.))
            bone(side+"Hand", side+"Forearm", (.48*sign, 1.1, .2))
            bone(side+"Thigh", "Pelvis", (.11*sign, .935, -.005))
            bone(side+"Calf", side+"Thigh", (.15*sign, .52, .025))
            bone(side+"Foot", side+"Calf", (.19*sign, .095, .01))
            for x, z in ((.15, -.04), (.23, 0.), (.19, .13)):
                vertices.append((x*sign, 0., z))
                indices.append((self.joints[side+"Foot"][0], 0, 0, 0))
        count = len(d["nodes"])
        bind = np.tile(np.eye(4), (count, 1, 1))
        bind[:, 3, :3] = [-v for _, v in self.joints.values()]
        d["skins"].append(dict(skeleton=0, joints=list(range(count)), inverseBindMatrices=self.ac(bind, "MAT4")))
        attrs = {"POSITION": self.ac(vertices, "VEC3"), "NORMAL": self.ac([[0, 1, 0]]*6, "VEC3"),
                 "JOINTS_0": self.ac(indices, "VEC4", "u1"),
                 "WEIGHTS_0": self.ac([[255, 0, 0, 0]]*6, "VEC4", "u1", True),
                 "TEXCOORD_0": self.ac([[0, 0], [1, 0], [.5, 1]]*2, "VEC2")}
        self.primitive = dict(attributes=attrs, indices=self.ac([0, 1, 2, 3, 5, 4], "SCALAR", "<u2"), material=0)
        d["meshes"].append(dict(primitives=[self.primitive]))
        d["nodes"].append({"mesh": 0, "skin": 0})
        d["scenes"][0]["nodes"].append(count)
        img = io.BytesIO()
        Image.new("RGB", (5, 3), "#543210").save(img, "PNG")
        d["images"] = [{"mimeType": "image/png", "bufferView": self.view(img.getvalue())}]
        d["textures"] = [{"source": 0}]
        d["materials"] = [{"pbrMetallicRoughness": {"baseColorTexture": {"index": 0}}}]

    def view(self, data):
        self.bin.extend(b"\0" * (-len(self.bin) % 4))
        self.doc["bufferViews"].append(dict(buffer=0, byteLength=len(data), byteOffset=len(self.bin)))
        self.bin.extend(data)
        return len(self.doc["bufferViews"]) - 1

    def ac(self, data, kind, dtype="<f4", normalized=False):
        values = np.asarray(data, dtype=dtype)
        entry = dict(bufferView=self.view(values.tobytes()), componentType={"<f4": 5126, "u1": 5121, "<u2": 5123}[dtype],
                     count=len(data), type=kind, normalized=normalized)
        if not self.doc["accessors"] or len(self.doc["accessors"]) == 1:
            if kind == "VEC3":
                entry.update(min=values.min(0).tolist(), max=values.max(0).tolist())
        self.doc["accessors"].append(entry)
        return len(self.doc["accessors"]) - 1

    def address(self, idx):
        return self.doc["bufferViews"][self.doc["accessors"][idx]["bufferView"]]["byteOffset"]

    def save(self, path):
        self.doc["buffers"][0]["byteLength"] = len(self.bin)
        j = json.dumps(self.doc).encode()
        j += b" " * (-len(j) % 4)
        b = bytes(self.bin) + b"\0" * (-len(self.bin) % 4)
        path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28+len(j)+len(b), len(j), b"JSON")
                         + j + struct.pack("<I4s", len(b), b"BIN\0") + b)
        return path


class Tests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.src = Path(directory.name) / "actor.glb"
        self.dst = self.src.with_name("animated.glb")
        self.f = Fixture()
        self.f.save(self.src)

    def test_pack_and_texture_mips(self):
        a = audit(self.src)
        self.assertEqual(a, audit(self.src))
        m = a["metrics"]
        self.assertEqual((m["triangles"], m["surfaces"], m["weighted_joints"]), (2, 1, 2))
        self.assertEqual(m["rgba8_mip_bytes"], (5*3 + 2 + 1)*4)
        self.assertEqual(m["block4x4_16B_mip_bytes"], 16*4)
        self.assertEqual(m["raw_bytes"], self.src.stat().st_size)
        self.assertEqual(a["visual_acceptance"], "unverified")

    def test_instances_and_lod_budgets(self):
        f = self.f
        for _ in range(3):
            f.doc["scenes"][0]["nodes"].append(len(f.doc["nodes"]))
            f.doc["nodes"].append(dict(mesh=0, skin=0))
        f.save(self.src)
        a = audit(self.src, "crowd")
        self.assertEqual(a["metrics"]["triangles"], 8)
        self.assertEqual(a["metrics"]["materials"], 1)
        self.assertEqual(a["metrics"]["images"], 1)
        self.assertIn("surfaces", a["over_budget"])
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(main(["--profile", "crowd", "--strict-budget", str(self.src)]), 2)
            self.assertEqual(main(["--profile", "world", "--strict-budget", str(self.src)]), 0)

    def test_external_and_forbidden_dependencies(self):
        folder, f = self.src.parent, self.f
        g = folder / "external.gltf"
        (folder / "data.bin").write_bytes(f.bin)
        f.doc["buffers"][0]["uri"] = "data.bin"
        g.write_text(json.dumps(f.doc))
        self.assertEqual(audit(g)["metrics"]["raw_bytes"], g.stat().st_size+len(f.bin))
        for uri in ("../data.bin", "%2E%2E/data.bin", "/data.bin", "https://invalid.example/mesh"):
            f.doc["buffers"][0]["uri"] = uri
            g.write_text(json.dumps(f.doc))
            with self.assertRaises(ValueError):
                audit(g)

    def test_sparse_rows(self):
        f = self.f
        ac = dict(componentType=5126, count=3, type="SCALAR", sparse={
            "count": 1, "indices": {"bufferView": f.view(b"\1"), "componentType": 5121},
            "values": {"bufferView": f.view(struct.pack("<f", .5))}})
        f.doc["accessors"].append(ac)
        a = Asset(f.save(self.src))
        self.assertEqual(list(a.rows(len(a.doc["accessors"])-1)), [(0,), (.5,), (0,)])

    def test_reject_mutations(self):
        for kind in ("index", "weight", "joint", "normal", "uv", "cycle", "accessor", "view", "bind", "image", "rig"):
            with self.subTest(kind=kind):
                f = Fixture()
                attrs = f.primitive["attributes"]
                if kind == "index":
                    f.bin[f.address(f.primitive["indices"])] = 6
                elif kind == "weight":
                    f.bin[f.address(attrs["WEIGHTS_0"])] = 0
                elif kind == "joint":
                    f.bin[f.address(attrs["JOINTS_0"])] = 24
                elif kind == "normal":
                    struct.pack_into("<f", f.bin, f.address(attrs["NORMAL"]), float("nan"))
                elif kind == "uv":
                    del attrs["TEXCOORD_0"]
                elif kind == "cycle":
                    f.doc["nodes"][1]["children"].append(0)
                elif kind == "accessor":
                    f.doc["accessors"][attrs["POSITION"]]["byteOffset"] = 128
                elif kind == "view":
                    f.doc["bufferViews"][0]["byteLength"] = 999999
                elif kind == "bind":
                    f.doc["accessors"][0]["count"] -= 1
                elif kind == "image":
                    f.doc["images"][0]["mimeType"] = "image/jpeg"
                elif kind == "rig":
                    del f.doc["nodes"][-1]["skin"]
                with self.assertRaises(ValueError):
                    audit(f.save(self.src))

    def test_lod_distance_to_face_edge_and_point(self):
        tris = np.array([[[0., 0., 0.], [1., 0., 0.], [0., 1., 0.]]])
        query = np.array([[.1, .1, .7], [.5, -.3, .4], [2., 0., .5], [0., 0., 0.]])
        np.testing.assert_allclose(distances(query, tris), [.7, .5, np.sqrt(1.25), 0.])
        rng = np.random.default_rng(43)
        points, mesh = rng.random((67, 3)), rng.random((103, 3, 3))
        brute = [point_triangle_sq(np.repeat([p], len(mesh), axis=0), mesh).min() for p in points]
        np.testing.assert_allclose(distances(points, mesh), np.sqrt(brute), atol=1e-12)

    def test_malformed_header_exit_status(self):
        self.src.write_bytes(self.src.read_bytes()[:-4])
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(main([str(self.src)]), 1)

    def test_motion_and_nonclosing_loop(self):
        one = embed(self.src, self.dst)
        self.assertEqual(one, embed(self.src, self.dst))
        self.assertEqual(evaluate(self.dst)["issues"], [])
        self.assertEqual(audit(self.dst)["metrics"]["animations"], 2)
        a = Asset(self.dst)
        animated = self.f
        animated.doc, animated.bin = a.doc, bytearray(a.buffers[0])
        idx = a.doc["animations"][0]["samplers"][0]["output"]
        struct.pack_into("<f", animated.bin, animated.address(idx), .2)
        with self.assertRaisesRegex(ValueError, "nonclosing loop"):
            evaluate(animated.save(self.dst))


if __name__ == "__main__":
    unittest.main()
