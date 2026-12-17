"""Offline tests: python3 -m unittest discover -s tools -p test_identity.py -v"""
import json
import math
import os
from pathlib import Path
import struct
import tempfile
import unittest

from face_check import audit, bind, capture
from identity_morphs import HERE, IDS, REVIEW, Stencil, distance, roster, signature, dry_run


def fixture(path, actor, xyz, faces, source, delta=None, node_weight=None):
    """Temporary geometry-only GLB; no character, no installed game data."""
    raw = bytearray()
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
           "nodes": [{"name": actor, "mesh": 0}], "meshes": [{"primitives": []}],
           "accessors": [], "bufferViews": [],
           "materials": [{"name": "Face Neck Hands", "pbrMetallicRoughness":
                         {"baseColorFactor": [1, .2 if actor.endswith("1") else .8, .2, 1]}}]}

    def stream(rows, scalar=False):
        start = len(raw)
        for row in rows:
            raw.extend(struct.pack("<H" if scalar else "<3f", *row))
        i = len(doc["accessors"])
        doc["bufferViews"].append({"buffer": 0, "byteOffset": start, "byteLength": len(raw)-start})
        doc["accessors"].append({"bufferView": i, "count": len(rows), "componentType": 5123 if scalar else 5126,
                                "type": "SCALAR" if scalar else "VEC3"})
        raw.extend(b"\0" * (-len(raw) % 4))
        return i

    part = {"attributes": {"POSITION": stream(xyz)}, "material": 0,
            "indices": stream([(i,) for tri in faces for i in tri], scalar=True)}
    doc["meshes"][0]["primitives"].append(part)
    if delta is not None:
        part["targets"] = [{"POSITION": stream(delta)}]
        doc["meshes"][0]["weights"] = [1.]
        if node_weight is not None:
            doc["nodes"][0]["weights"] = [node_weight]
    doc["buffers"] = [{"byteLength": len(raw)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28+len(text)+len(raw), len(text), b"JSON")
                     + text + struct.pack("<I4s", len(raw), b"BIN\0") + raw)
    mapping = bind(path, source)
    path.with_suffix(".face.json").write_text(json.dumps(mapping))
    return mapping


class GeometryTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.a, self.b = Path(tmp.name)/"a.glb", Path(tmp.name)/"b.glb"
        self.actors = {"F01M01", "F01M02"}
        self.p = [(math.sin(i*.7), math.cos(i*.7), i*.06) for i in range(len(IDS))]
        self.f = [(0, i, i+1) for i in range(1, len(IDS)-1)]

    def test_no_credit_for_scale_rotation_recolor_or_vertex_order(self):
        fixture(self.a, "F01M01", self.p, self.f, list(IDS))
        q = [(5*y + 2, 3 - 5*x, 5*z) for x, y, z in reversed(self.p)]
        fixture(self.b, "F01M02", q, self.f, list(reversed(IDS)))
        r = audit([self.a, self.b], self.actors)
        self.assertEqual(r["geometric_comparison"]["flags"][0]["reason"], "same_landmark_shape")

    def test_node_weights_override_default_morph(self):
        fixture(self.a, "F01M01", self.p, self.f, list(IDS))
        delta = [(0., 0., .45*math.sin(2*i)) for i in range(len(IDS))]
        for node_weight, result in ((None, "NO_FLAGS_IN_SAMPLE"), (0, "REVIEW")):
            fixture(self.b, "F01M02", self.p, self.f, list(IDS), delta, node_weight)
            self.assertEqual(audit([self.a, self.b], self.actors)["result"], result)

    def test_tiny_noise_is_not_a_new_shape(self):
        a = signature(self.p)
        b = signature([(x + .002*math.cos(y), y, z) for x, y, z in self.p])
        self.assertLess(distance(a, b), REVIEW)

    def test_reject_stale_or_invalid_bindings(self):
        m = fixture(self.a, "F01M01", self.p, self.f, list(IDS))
        with self.assertRaises(ValueError):
            bind(self.a, [IDS[0]]*len(IDS))
        with self.assertRaises(ValueError):
            capture(self.a, dict(m, vertices=[0]*len(IDS)))
        fixture(self.a, "F01M02", self.p, self.f, list(IDS))
        with self.assertRaises(ValueError):
            capture(self.a, m)

    def test_single_asset_not_a_comparison(self):
        fixture(self.a, "F01M01", self.p, self.f, list(IDS))
        self.assertEqual(audit([self.a], self.actors)["result"], "INSUFFICIENT_PAIRS")
        with self.assertRaises(ValueError):
            audit([self.a, self.a], self.actors)

    def test_invalid_geometry(self):
        with self.assertRaises(ValueError):
            signature([(0., 0., 0.)]*len(IDS))
        with self.assertRaises(ValueError):
            signature([*self.p[:-1], (0., float("nan"), 0.)])

    @unittest.skipUnless(os.getenv("OROM_HM08"), "set OROM_HM08 to the pinned makehuman/data for real geometric probes")
    def test_cc0_geometry_controls(self):
        data = Path(os.environ["OROM_HM08"])
        rows = roster(Path(os.getenv("OROM_ROSTER", HERE.parent/"roster/roster.json")))
        s = Stencil(data)
        mixes, report = dry_run(rows, s)
        self.assertEqual(report["geometric_comparison"]["pairs"], 12561)
        self.assertFalse(report["geometric_comparison"]["flags"])
        source = sorted({i for a, b, c, *_ in s.triangles for i in (a, b, c)})
        remap = {v: i for i, v in enumerate(source)}
        faces = [(remap[a], remap[b], remap[c]) for a, b, c, *_ in s.triangles]

        def patch(actor):
            p = {i: list(s.patch[i]) for i in source}
            for tag, weight in sorted(mixes[actor].items()):
                for i, a, b, c in s.skin_deltas[tag]:
                    if i in p:
                        for j, d in enumerate((a, b, c)):
                            p[i][j] += weight*d
            return list(p.values())

        # Same real geometry under different materials: must trigger.
        qa = patch("F01M01")
        fixture(self.a, "F01M01", qa, faces, source)
        fixture(self.b, "F01M02", qa, faces, source)
        same = audit([self.a, self.b], self.actors)
        self.assertEqual(same["result"], "REVIEW")
        # Same material as preceding B, but genuinely displaced coordinates.
        fixture(self.b, "F01M02", patch("F01M02"), faces, source)
        other = audit([self.a, self.b], self.actors)
        self.assertEqual(other["result"], "NO_FLAGS_IN_SAMPLE")
        print(json.dumps({"scope": "temporary CC0 neutral face-patch GLBs, not characters",
                          "triangles_per_fixture": len(faces), "vertices_per_fixture": len(source),
                          "same_geometry_recolored": same["geometric_comparison"],
                          "changed_coordinates": other["geometric_comparison"]}, indent=2))


if __name__ == "__main__":
    unittest.main()

