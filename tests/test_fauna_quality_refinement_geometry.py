"""Pure authored-coordinate regressions; no Blender/Godot or exported-asset PASS.

The source-only loader selects named math functions without importing bpy or
running main. Native export, skin/contact, art and material gates stay separate.
"""
import ast
from collections import Counter
import math
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "tools/build_rural_goat.py"
NAMES = {"smooth", "_vector_add", "_vector_sub", "_vector_scale", "_vector_dot",
         "_vector_cross", "_vector_unit", "horn_geometry", "ear_geometry", "hoof_geometry"}
module = ast.parse(SOURCE.read_text())
nodes = [node for node in module.body if isinstance(node, ast.FunctionDef) and node.name in NAMES]
assert {node.name for node in nodes} == NAMES
functions = {"math": math}
exec(compile(ast.Module(body=nodes, type_ignores=[]), str(SOURCE), "exec"), functions)


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(value):
    length = math.sqrt(dot(value, value))
    return tuple(x / length for x in value)


def triangles(faces):
    return sum(len(face) - 2 for face in faces)


class RefinementGeometry(unittest.TestCase):
    def closed_surface(self, vertices, faces):
        self.assertTrue(all(all(math.isfinite(x) for x in point) for point in vertices))
        edges = Counter()
        signed_volume = 0.0
        for face in faces:
            self.assertGreaterEqual(len(face), 3)
            self.assertEqual(len(face), len(set(face)))
            self.assertTrue(all(0 <= index < len(vertices) for index in face))
            for a, b in zip(face, face[1:] + face[:1]):
                edges[(a, b)] += 1
            anchor = vertices[face[0]]
            for index in range(1, len(face) - 1):
                b, c = vertices[face[index]], vertices[face[index + 1]]
                self.assertGreater(math.sqrt(dot(cross(sub(b, anchor), sub(c, anchor)), cross(sub(b, anchor), sub(c, anchor)))), 1.e-11)
                signed_volume += dot(anchor, cross(b, c)) / 6.0
        self.assertTrue(all(count == 1 and edges[(b, a)] == 1 for (a, b), count in edges.items()))
        self.assertGreater(signed_volume, 0.0)

    def test_both_horns_are_closed_without_reference_axis_pinches(self):
        for side in (-1, 1):
            vertices, faces = functions["horn_geometry"](side)
            self.assertEqual((len(vertices), triangles(faces)), (156, 308))
            self.closed_surface(vertices, faces)
            radial = []
            old_radial = []
            centers = [(side * (.075 + .07 * i / 12), 1.25 + .31 * math.sin(i / 12 * 1.46), -.75 + .21 * (i / 12) ** 2) for i in range(13)]
            for index, center in enumerate(centers):
                tangent = unit(sub(centers[min(index + 1, 12)], centers[max(index - 1, 0)]))
                ring = vertices[index * 12:(index + 1) * 12]
                mean = tuple(sum(point[axis] for point in ring) / 12 for axis in range(3))
                self.assertLess(math.dist(mean, center), 1.e-12)
                radius = .040 * (1 - index / 12) ** .68 + .001
                for point in ring:
                    self.assertAlmostEqual(math.dist(point, center), radius, places=12)
                    self.assertAlmostEqual(dot(sub(point, center), tangent), 0.0, places=12)
                radial.append(unit(sub(ring[0], center)))
                reference = (0, 1, 0) if abs(tangent[1]) < .94 else (1, 0, 0)
                old_radial.append(unit(cross(tangent, reference)))
            self.assertLess(min(dot(a, b) for a, b in zip(old_radial, old_radial[1:])), .44)
            self.assertGreater(min(dot(a, b) for a, b in zip(radial, radial[1:])), .98)

    def test_mirrored_and_actual_root_ears_have_closed_thickness_and_frontal_span(self):
        right = functions["ear_geometry"](1, (.101, 1.205, -.745))
        left = functions["ear_geometry"](-1, (-.101, 1.205, -.745))
        # Actual frozen mesh02 manifest roots, not just ideal symmetric inputs.
        # This checks authored coordinates; export attachment still needs its
        # original decoded-skin and native posed checks after generation.
        actual_roots = [(-1, (-.07898840308189392, 1.2050000429153442, -.7450000047683716)),
                        (1, (.0791269838809967, 1.2050000429153442, -.7450000047683716))]
        actual = []
        for side, root in actual_roots:
            geometry = functions["ear_geometry"](side, root)
            actual.append(geometry)
            root_mean = tuple(sum(point[axis] for point in geometry[0][:7]) / 7 for axis in range(3))
            self.assertLess(math.dist(root_mean, root), 1.e-12)
        for vertices, faces, mask in (right, left, *actual):
            self.assertEqual((len(vertices), triangles(faces)), (112, 220))
            self.closed_surface(vertices, faces)
            self.assertEqual(len(vertices), len(mask))
            self.assertTrue(all(0.0 <= value <= 1.0 for value in mask))
            self.assertIn(0.0, mask)
            self.assertIn(1.0, mask)
            self.assertTrue(any(0.0 < value < 1.0 for value in mask))
            for index in range(56):
                thickness = math.dist(vertices[index], vertices[index + 56])
                self.assertGreaterEqual(thickness, .004 - 1.e-12)
                self.assertLessEqual(thickness, .0075 + 1.e-12)
            # The middle ring's actual Y silhouette must expose an inner leaf;
            # the old globally-Z span presented only its thin edge frontally.
            ring = vertices[3 * 7:4 * 7]
            self.assertGreater(max(p[1] for p in ring) - min(p[1] for p in ring), .07)
        for a, b in zip(right[0], left[0]):
            self.assertLess(math.dist((-a[0], a[1], a[2]), b), 1.e-12)

    def test_hoof_extra_wall_ring_preserves_every_original_bearing_vertex(self):
        outline = [(-.62, -1), (.62, -1), (1, -.68), (1, .58), (.64, 1), (-.64, 1), (-1, .58), (-1, -.68)]
        for x in (-.185, .185):
            for z in (-.413, .407):
                for split in (-1, 1):
                    vertices, faces = functions["hoof_geometry"](x, z, split)
                    self.assertEqual((len(vertices), triangles(faces)), (40, 76))
                    self.closed_surface(vertices, faces)
                    expected = [(x + split * .027 + u * .023 * .88, .003, z + v * (.074 if v < 0 else .064)) for u, v in outline]
                    self.assertEqual(vertices[:8], expected)
                    self.assertEqual(sum(abs(p[1] - .003) < 1.e-12 for p in vertices), 8)
                    self.assertAlmostEqual(max(p[1] for p in vertices), .102)

    def test_authored_component_delta_fits_remaining_triangle_budget(self):
        # Actual frozen mesh02:11326 triangles, d076d4f2. These are only pure
        # component counts; a later real export must independently enforce cap.
        ears = 2 * (triangles(functions["ear_geometry"](1, (.101, 1.205, -.745))[1]) - 164)
        hooves = 8 * (triangles(functions["hoof_geometry"](.185, -.413, 1)[1]) - 60)
        horns = 2 * (triangles(functions["horn_geometry"](1)[1]) - 308)
        self.assertEqual((ears, hooves, horns), (112, 128, 0))
        self.assertEqual(11326 + ears + hooves + horns, 11566)
        self.assertLessEqual(11326 + ears + hooves + horns, 12000)


if __name__ == "__main__":
    unittest.main()
