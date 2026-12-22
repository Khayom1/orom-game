import ast
import copy
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import struct
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class SteeringRimPatchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rim = load("tested_rim_patch", ROOT / "tools/steering_quality_rim_patch.py")
        cls.cabin = load("tested_prior_cabin_patch", ROOT / "tools/cabin_quality_model_patch.py")
        cls.proof = json.loads((ROOT / "assets/vehicles/instruments/rim_patch.json").read_text())
        cls.records = cls.rim.check_all()
        cls.candidates = {row["path"]: (ROOT / row["path"]).read_bytes() for row in cls.records}
        cls.priors = {row["path"]: cls.rim.restore_prior(row, cls.candidates[row["path"]]) for row in cls.records}

    def altered(self, record, mutate):
        doc, blob, _ = self.rim.unpack(self.candidates[record["path"]])
        blob = bytearray(blob)
        mutate(doc, blob)
        raw = self.rim.pack(json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode(), bytes(blob))
        forged = copy.deepcopy(record)
        forged["candidate_sha256"] = self.rim.sha(raw)
        return forged, raw

    def test_both_exact_prior_assets_reconstruct(self):
        for record in self.records:
            self.assertEqual(self.rim.sha(self.priors[record["path"]]), self.rim.MODELS[record["path"]]["sha256"])
            rebuilt, proof = self.rim.patch(self.priors[record["path"]], record["path"])
            self.assertEqual(rebuilt, self.candidates[record["path"]])
            self.assertEqual(proof, record)

    def test_instrument_phase_and_original_model_reconstruct(self):
        old = json.loads((ROOT / "assets/vehicles/instruments/model_patch.json").read_text())
        for record in old["models"]:
            self.assertEqual(self.cabin.validate(record, self.candidates[record["path"]]), record["removed_triangles"])
            self.assertEqual(self.cabin.validate(record, self.priors[record["path"]]), record["removed_triangles"])

    def test_original_instrument_proof_is_byte_exact(self):
        actual = (ROOT / "assets/vehicles/instruments/model_patch.json").read_bytes()
        prior = subprocess.check_output(["git", "-C", str(ROOT), "show", self.rim.BASE_COMMIT + ":assets/vehicles/instruments/model_patch.json"])
        self.assertEqual(actual, prior)
        self.assertEqual(self.proof["prior_instrument_proof_sha256"], self.rim.sha(actual))

    def test_every_prior_binary_byte_and_position_accessor_is_retained(self):
        for record in self.records:
            old_doc, old_bin, _ = self.rim.unpack(self.priors[record["path"]])
            new_doc, new_bin, _ = self.rim.unpack(self.candidates[record["path"]])
            self.assertEqual(new_bin[:len(old_bin)], old_bin)
            for mesh in old_doc["meshes"]:
                for primitive in mesh["primitives"]:
                    index = primitive["attributes"]["POSITION"]
                    self.assertEqual(new_doc["accessors"][index], old_doc["accessors"][index])
                    self.assertEqual(self.rim.values(new_doc, new_bin, index), self.rim.values(old_doc, old_bin, index))

    def test_only_two_accessor_redirects_and_appended_arrays_change_json(self):
        for record in self.records:
            old, _, _ = self.rim.unpack(self.priors[record["path"]])
            new, _, _ = self.rim.unpack(self.candidates[record["path"]])
            self.assertEqual(len(new["accessors"]), len(old["accessors"]) + 2)
            self.assertEqual(len(new["bufferViews"]), len(old["bufferViews"]) + 2)
            primitive = new["meshes"][record["mesh"]]["primitives"][record["primitive"]]
            primitive["attributes"]["NORMAL"] = record["old_normal_accessor"]
            primitive["indices"] = record["old_index_accessor"]
            new["accessors"] = new["accessors"][:-2]
            new["bufferViews"] = new["bufferViews"][:-2]
            new["buffers"] = old["buffers"]
            self.assertEqual(new, old)

    def test_same_rim_dimensions_point_counts_and_outward_manifold(self):
        expected = [(480, 960, .022), (320, 640, .021)]
        for record, (vertices, triangles, tube) in zip(self.records, expected):
            self.assertEqual((record["rim_vertices"], record["rim_triangles"]), (vertices, triangles))
            self.assertEqual(record["radius_m"], .19)
            self.assertEqual(record["tube_radius_m"], tube)
            self.assertLess(record["point_set_max_rounding_deviation_m"], 1e-6)
            self.assertGreater(record["minimum_outward_face_normal_cosine"], .95)

    def test_pickup_airbag_indices_and_normals_are_unchanged(self):
        record = self.records[1]
        old, old_bin, _ = self.rim.unpack(self.priors[record["path"]])
        new, new_bin, _ = self.rim.unpack(self.candidates[record["path"]])
        positions = self.rim.values(old, old_bin, record["position_accessor"])
        old_normals = self.rim.values(old, old_bin, record["old_normal_accessor"])
        new_normals = self.rim.values(new, new_bin, record["new_normal_accessor"])
        old_indices = self.rim.values(old, old_bin, record["old_index_accessor"])
        new_indices = self.rim.values(new, new_bin, record["new_index_accessor"])
        centre = {i for i, p in enumerate(positions) if math.hypot(p[0], p[1]) < .15}
        self.assertEqual(len(centre), 56)
        for i in centre:
            self.assertEqual(struct.pack("<3f", *old_normals[i]), struct.pack("<3f", *new_normals[i]))
        count = 0
        for i in range(0, len(old_indices), 3):
            if old_indices[i] in centre:
                self.assertEqual(old_indices[i:i + 3], new_indices[i:i + 3])
                count += 1
        self.assertEqual(count, 108)

    def test_generators_change_only_dedicated_ring_recipe(self):
        cases = [
            ("tools/build_vehicle.py", "def panel(",
             "steering_ring('leather steering rim',center,r,.022,'Steering','Dark leather',48,10)",
             "points=[center+Vector((r*math.cos(i*2*math.pi/48),r*math.sin(i*2*math.pi/48),0)) for i in range(48)]\ntube('leather steering rim',points,.022,'Steering','Dark leather',10,True)",
             "555fa5bebe25a6d4cbe16824e70e0f7792586c577f398b88d6a7d7caf135e524"),
            ("tools/build_rural_pickup.py", "# Separate ladder rails",
             "steering_ring('rubber steering rim',c,.19,.021,'Steering','Work graphite',40,8)",
             "tube('rubber steering rim',[c+Vector((.19*math.cos(i*math.tau/40),.19*math.sin(i*math.tau/40),0)) for i in range(40)],.021,'Steering','Work graphite',8,True)",
             "6f040a729b40e552ac679f03f4e17efc4725e2837f74f572278be1436f2480d4"),
        ]
        for path, end, new_call, old_call, original_sha in cases:
            text = (ROOT / path).read_text()
            ast.parse(text)
            start = text.index("def steering_ring(")
            stop = text.index(end, start)
            function = text[start:stop]
            self.assertIn("normals_split_custom_set_from_vertices", function)
            self.assertNotIn("abs(axis.y)", function)
            self.assertEqual(text.count(new_call), 1)
            restored = (text[:start] + text[stop:]).replace(new_call, old_call)
            self.assertEqual(hashlib.sha256(restored.encode()).hexdigest(), original_sha)

    def test_no_blender_reexport_is_claimed(self):
        self.assertIs(self.proof["blender_reexport_performed"], False)
        for record in self.records:
            self.assertTrue(record["all_prior_binary_bytes_preserved"])
            self.assertTrue(record["all_position_accessor_bytes_unchanged"])

    def test_reject_position_mutation_even_if_outer_hash_is_resealed(self):
        record = self.records[0]
        def mutate(doc, blob):
            accessor = doc["accessors"][record["position_accessor"]]
            offset = doc["bufferViews"][accessor["bufferView"]]["byteOffset"] + accessor.get("byteOffset", 0)
            struct.pack_into("<f", blob, offset, struct.unpack_from("<f", blob, offset)[0] + .001)
        forged, raw = self.altered(record, mutate)
        with self.assertRaises(ValueError):
            self.rim.restore_prior(forged, raw)

    def test_reject_pivot_mutation_even_if_outer_hash_is_resealed(self):
        record = self.records[0]
        def mutate(doc, _blob):
            next(n for n in doc["nodes"] if n.get("name") == "Steering")["translation"][0] += .01
        forged, raw = self.altered(record, mutate)
        with self.assertRaises(ValueError):
            self.rim.restore_prior(forged, raw)

    def test_reject_material_mutation_even_if_outer_hash_is_resealed(self):
        record = self.records[0]
        def mutate(doc, _blob):
            doc["materials"][0]["name"] = "Out of scope altered material"
        forged, raw = self.altered(record, mutate)
        with self.assertRaises(ValueError):
            self.rim.restore_prior(forged, raw)

    def test_reject_unrelated_normal_mutation_in_new_accessor(self):
        record = self.records[1]
        def mutate(doc, blob):
            points = self.rim.values(doc, bytes(blob), record["position_accessor"])
            index = next(i for i, p in enumerate(points) if math.hypot(p[0], p[1]) < .15)
            accessor = doc["accessors"][record["new_normal_accessor"]]
            offset = doc["bufferViews"][accessor["bufferView"]]["byteOffset"] + index * 12
            struct.pack_into("<3f", blob, offset, .1, .2, .3)
        forged, raw = self.altered(record, mutate)
        with self.assertRaises(ValueError):
            self.rim.restore_prior(forged, raw)

    def test_reject_non_rim_triangle_mutation_in_new_accessor(self):
        record = self.records[1]
        def mutate(doc, blob):
            points = self.rim.values(doc, bytes(blob), record["position_accessor"])
            indices = self.rim.values(doc, bytes(blob), record["new_index_accessor"])
            index = next(i for i, v in enumerate(indices) if math.hypot(points[v][0], points[v][1]) < .15)
            accessor = doc["accessors"][record["new_index_accessor"]]
            fmt = {5123: "H", 5125: "I"}[accessor["componentType"]]
            offset = doc["bufferViews"][accessor["bufferView"]]["byteOffset"] + index * struct.calcsize(fmt)
            struct.pack_into("<" + fmt, blob, offset, (indices[index] + 1) % len(points))
        forged, raw = self.altered(record, mutate)
        with self.assertRaises(ValueError):
            self.rim.restore_prior(forged, raw)

    def test_reject_forged_recipe_source_hash(self):
        record = copy.deepcopy(self.records[0])
        record["recipe_sources"]["tools/build_vehicle.py"] = "0" * 64
        with self.assertRaises(ValueError):
            self.rim.restore_prior(record, self.candidates[record["path"]])

    def test_reject_modified_prior_json(self):
        record = copy.deepcopy(self.records[0])
        record["prior_json_base64"] = "e30="
        with self.assertRaises((ValueError, KeyError)):
            self.rim.restore_prior(record, self.candidates[record["path"]])

    def test_reject_applying_again_or_unknown_model(self):
        record = self.records[0]
        with self.assertRaises(ValueError):
            self.rim.patch(self.candidates[record["path"]], record["path"])
        with self.assertRaises(ValueError):
            self.rim.patch(self.priors[record["path"]], "assets/not-an-authorized-model.glb")

    def test_prior_validator_does_not_accept_unrelated_successor(self):
        record = self.records[0]
        old = json.loads((ROOT / "assets/vehicles/instruments/model_patch.json").read_text())["models"][0]
        forged, raw = self.altered(record, lambda doc, _blob: doc.update({"extras": {"unapproved": True}}))
        with self.assertRaises(ValueError):
            self.cabin.validate(old, raw)


if __name__ == "__main__":
    unittest.main()
