"""In-memory mutations of the immutable exported goat; no engine or binary fixtures."""

import copy
import json
from pathlib import Path
import struct
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import fauna_quality_mesh_contract as contract


def pack_glb(document, binary):
    document = copy.deepcopy(document)
    document["buffers"][0]["byteLength"] = len(binary)
    encoded = json.dumps(document, separators=(",", ":"), allow_nan=False).encode()
    encoded += b" " * (-len(encoded) % 4)
    binary = bytes(binary) + b"\0" * (-len(binary) % 4)
    length = 12 + 8 + len(encoded) + 8 + len(binary)
    return (struct.pack("<III", 0x46546C67, 2, length)
            + struct.pack("<II", len(encoded), 0x4E4F534A) + encoded
            + struct.pack("<II", len(binary), 0x004E4942) + binary)


def accessor_location(document, accessor_id):
    accessor = document["accessors"][accessor_id]
    view = document["bufferViews"][accessor["bufferView"]]
    return view.get("byteOffset", 0) + accessor.get("byteOffset", 0)


class MeshContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.reference_raw, manifest = contract.load_reference()
        cls.reference_manifest = contract.strict_json(manifest, "reference manifest")
        parsed = contract.Glb(cls.reference_raw)
        cls.document, cls.binary = parsed.doc, parsed.binary

    def candidate(self, edit=None, manifest_edit=None):
        document = copy.deepcopy(self.document)
        binary = bytearray(self.binary)
        if edit:
            edit(document, binary)
        raw = pack_glb(document, binary)
        manifest = copy.deepcopy(self.reference_manifest)
        manifest.update(sha256=contract.digest(raw), bytes=len(raw), triangles=sum(
            document["accessors"][p["indices"]]["count"] // 3
            for p in document["meshes"][0]["primitives"]))
        if manifest_edit:
            manifest_edit(manifest)
        return raw, manifest

    def verify(self, edit=None, manifest_edit=None):
        raw, manifest = self.candidate(edit, manifest_edit)
        return contract.compare(raw, manifest, self.reference_raw, self.reference_manifest)

    def rejects(self, pattern, edit=None, manifest_edit=None):
        with self.assertRaisesRegex(contract.ContractError, pattern):
            self.verify(edit, manifest_edit)

    def test_reference_has_64_actual_indexed_rigid_bearing_points(self):
        result = contract.compare(self.reference_raw, self.reference_manifest,
                                  self.reference_raw, self.reference_manifest)
        self.assertTrue(result["passed"])
        self.assertEqual(result["triangles"], 9640)
        self.assertEqual(set(result["bones"]), contract.EXPECTED_JOINTS)
        for foot in result["bearing_geometry"].values():
            self.assertEqual(len(foot["raw"]), 16)
            self.assertEqual(len(foot["model"]), 16)
            self.assertGreater(foot["vertices"], 16)  # Split face-boundary vertices are deduplicated.
            self.assertLess(foot["max_model_plane_error_m"], contract.MODEL_PLANE_EPSILON_M)
        muzzle = result["muzzle_surface_report"]
        self.assertEqual(muzzle["reference"], muzzle["candidate"])
        self.assertIsNotNone(muzzle["candidate"]["nearest"]["head_affected_coat"])

    def test_report_only_closest_triangle_handles_face_edge_vertex_and_degenerate(self):
        triangle = ((0, 0, 0), (1, 0, 0), (0, 1, 0))
        for point, expected in (((.2, .2, 1), (.2, .2, 0)),
                                ((.5, -.2, .1), (.5, 0, 0)),
                                ((-1, -1, 0), (0, 0, 0))):
            with self.subTest(point=point):
                actual = contract.closest_triangle(point, *triangle)
                for a, b in zip(actual, expected):
                    self.assertAlmostEqual(a, b, places=12)
        self.assertEqual(contract.closest_triangle((.5, 1, 0), (0, 0, 0), (1, 0, 0), (1, 0, 0)), (.5, 0, 0))

    def test_reordered_skin_slots_are_compared_by_joint_name(self):
        def edit(doc, binary):
            skin = doc["skins"][0]
            skin["joints"] = skin["joints"][::-1]
            start = accessor_location(doc, skin["inverseBindMatrices"])
            old = bytes(binary[start:start + 15 * 64])
            binary[start:start + 15 * 64] = b"".join(old[i*64:(i+1)*64] for i in reversed(range(15)))
            for primitive in doc["meshes"][0]["primitives"]:
                index = primitive["attributes"]["JOINTS_0"]
                start = accessor_location(doc, index)
                count = doc["accessors"][index]["count"] * 4
                binary[start:start+count] = bytes(14-x for x in binary[start:start+count])
        self.assertTrue(self.verify(edit)["passed"])

    def test_reordered_node_indices_do_not_change_the_named_contract(self):
        def edit(doc, _):
            old = doc["nodes"]
            remap = {i: len(old)-1-i for i in range(len(old))}
            doc["nodes"] = old[::-1]
            for node in doc["nodes"]:
                if "children" in node:
                    node["children"] = [remap[i] for i in node["children"]]
            for scene in doc["scenes"]:
                scene["nodes"] = [remap[i] for i in scene["nodes"]]
            doc["skins"][0]["joints"] = [remap[i] for i in doc["skins"][0]["joints"]]
        self.assertTrue(self.verify(edit)["passed"])

    def test_parent_global_transform_is_not_assumed_identity(self):
        def edit(doc, _):
            next(n for n in doc["nodes"] if n["name"] == "PastureGoatRig")["translation"] = [0, 1e-8, 0]
        self.rejects("global transform/hierarchy changed", edit)

    def test_named_inverse_bind_change_is_detected(self):
        def edit(doc, binary):
            start = accessor_location(doc, doc["skins"][0]["inverseBindMatrices"])
            struct.pack_into("<f", binary, start + 12 * 4, 1e-8)
        self.rejects("inverse bind matrices changed", edit)

    def test_parent_topology_and_joint_names_cannot_change(self):
        def rename(doc, _):
            doc["nodes"][0]["name"] = "ear_replacement"
        self.rejects("joint names changed", rename)
        def reparent(doc, _):
            body = next(n for n in doc["nodes"] if n["name"] == "body")
            head = next(n for n in doc["nodes"] if n["name"] == "head")
            ear = head["children"].pop()
            body["children"].append(ear)
        self.rejects("transform/hierarchy changed", reparent)

    def test_material_reordering_preserves_name_routing(self):
        def edit(doc, _):
            doc["materials"].reverse()
            for primitive in doc["meshes"][0]["primitives"]:
                primitive["material"] = 1 - primitive["material"]
        self.assertTrue(self.verify(edit)["passed"])

    def test_alpha_author_tags_remain_opaque(self):
        def edit(doc, binary):
            primitive = doc["meshes"][0]["primitives"][0]
            old = primitive["attributes"]["COLOR_0"]
            start = accessor_location(doc, old)
            count = doc["accessors"][old]["count"]
            values = [struct.unpack_from("<fff", binary, start + i * 12) for i in range(count)]
            offset = len(binary)
            for rgb in values:
                binary.extend(struct.pack("<ffff", *rgb, .5))
            view = len(doc["bufferViews"])
            doc["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": count*16, "target": 34962})
            primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
            doc["accessors"].append({"bufferView": view, "componentType": 5126, "type": "VEC4", "count": count})
        result = self.verify(edit)
        coat = next(row for row in result["surfaces"] if row["route"] == "coat")
        self.assertEqual((coat["alpha_mode"], coat["color_alpha_min"], coat["color_alpha_max"]), ("OPAQUE", .5, .5))
        self.assertGreater(coat["color_rgb_components_outside_0_1"], 0)  # Honest legacy range disclosure.

    def test_alpha_blending_and_renamed_route_are_rejected(self):
        for mode in ("MASK", "BLEND"):
            with self.subTest(mode=mode):
                self.rejects("must remain OPAQUE", lambda doc, _: doc["materials"][0].update(alphaMode=mode))
        self.rejects("material names/shader routing changed",
                     lambda doc, _: doc["materials"][0].update(name="different coat"))

    def test_buffer_bounds_and_normalized_interleaved_values(self):
        self.rejects("accessor exceeds bufferView bounds",
                     lambda doc, _: doc["accessors"][0].update(byteOffset=12))
        tiny = {"asset": {"version": "2.0"}, "buffers": [{"byteLength": 16}],
                "bufferViews": [{"buffer": 0, "byteLength": 16, "byteStride": 8}],
                "accessors": [{"bufferView": 0, "componentType": 5121, "type": "VEC4", "count": 2, "normalized": True}]}
        raw = bytes((0, 64, 128, 255, 1, 2, 3, 4, 255, 128, 64, 0, 5, 6, 7, 8))
        values = contract.Glb(pack_glb(tiny, raw)).accessors[0].values
        self.assertEqual(values, ((0, 64/255, 128/255, 1), (1, 128/255, 64/255, 0)))

    def test_nonfinite_values_and_bad_indices_are_rejected(self):
        def nan_normal(doc, binary):
            struct.pack_into("<f", binary, accessor_location(doc, 1), float("nan"))
        self.rejects("non-finite binary value", nan_normal)
        def bad_index(doc, binary):
            index = doc["meshes"][0]["primitives"][0]["indices"]
            struct.pack_into("<H", binary, accessor_location(doc, index), 65535)
        self.rejects("index out of range/restart", bad_index)

    def test_weight_normalization_and_influence_cap(self):
        def edit(doc, binary):
            index = doc["meshes"][0]["primitives"][0]["attributes"]["WEIGHTS_0"]
            start = accessor_location(doc, index)
            first = list(struct.unpack_from("<ffff", binary, start))
            first = [x*.9 for x in first]
            struct.pack_into("<ffff", binary, start, *first)
        self.rejects("weights do not sum to one", edit)
        self.rejects("more than four joint influences", lambda doc, _: doc["meshes"][0]["primitives"][0]["attributes"].update(JOINTS_1=4, WEIGHTS_1=5))

    def test_actual_bottom_points_and_rigid_weights_are_immutable(self):
        def move_point(doc, binary):
            p = doc["meshes"][0]["primitives"][1]
            index = p["attributes"]["POSITION"]
            start = accessor_location(doc, index)
            rows = [struct.unpack_from("<fff", binary, start + i*12) for i in range(doc["accessors"][index]["count"])]
            point = next(row for row in rows if abs(row[1]-.003) < 1e-7)
            for i, row in enumerate(rows):
                if row == point:
                    struct.pack_into("<fff", binary, start+i*12, row[0]+1e-4, row[1], row[2])
        self.rejects("exported raw bearing vertices changed", move_point)
        def wrong_bone(doc, binary):
            p = doc["meshes"][0]["primitives"][1]
            pos = p["attributes"]["POSITION"]
            start = accessor_location(doc, pos)
            vertex = next(i for i in range(doc["accessors"][pos]["count"])
                          if abs(struct.unpack_from("<fff", binary, start+i*12)[1]-.003) < 1e-7)
            binary[accessor_location(doc, p["attributes"]["JOINTS_0"]) + vertex*4] = 0
        self.rejects("bearing weight must be lower bone 1.0", wrong_bone)

    def test_manifest_anchors_and_asset_binding_are_immutable(self):
        self.rejects("muzzle_rest changed", manifest_edit=lambda m: m["muzzle_rest"].__setitem__(1, 1.066))
        self.rejects("manifest asset SHA/byte count mismatch", manifest_edit=lambda m: m.update(sha256="0"*64))
        with self.assertRaisesRegex(contract.ContractError, "immutable reference GLB SHA mismatch"):
            contract.compare(self.reference_raw, self.reference_manifest,
                             self.reference_raw[:-1] + bytes([self.reference_raw[-1] ^ 1]), self.reference_manifest)

    def test_triangle_and_byte_limits_are_enforced(self):
        def edit(doc, binary):
            p = doc["meshes"][0]["primitives"][0]
            old_index = p["indices"]
            start = accessor_location(doc, old_index)
            old_count = doc["accessors"][old_index]["count"]
            source = bytes(binary[start:start + old_count*2])
            count = 30003  # +6000 detail indices =12001 triangles.
            offset = len(binary)
            binary.extend((source * 2)[:count*2])
            view = len(doc["bufferViews"])
            doc["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": count*2, "target": 34963})
            p["indices"] = len(doc["accessors"])
            doc["accessors"].append({"bufferView": view, "componentType": 5123, "type": "SCALAR", "count": count})
        self.rejects("triangle budget exceeded: 12001", edit)
        with self.assertRaisesRegex(contract.ContractError, "GLB size must be < 650000"):
            contract.Glb(self.reference_raw + b"\0" * (650000-len(self.reference_raw)))

    def test_unsupported_or_ambiguous_input_fails_closed(self):
        for edit, pattern in (
            (lambda doc, _: doc["accessors"][0].update(sparse={}), "sparse accessors unsupported"),
            (lambda doc, _: doc.update(extensionsRequired=["unknown"]), "extensions unsupported"),
            (lambda doc, _: doc["nodes"][0].update(children=[0]), "invalid child/multiple parents"),
        ):
            with self.subTest(pattern=pattern):
                self.rejects(pattern, edit)
        with self.assertRaisesRegex(contract.ContractError, "duplicate key"):
            contract.strict_json(b'{"a":1,"a":2}', "test")


if __name__ == "__main__":
    unittest.main()
