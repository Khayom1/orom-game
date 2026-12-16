"""Protect exact reference bytes and derivative-safe water control flow.

Actual shader compilation/pixel equivalence is a separate required Mobile gate.
"""
from pathlib import Path
import hashlib
import json
import re
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[1]


def body(source, name):
    match = re.search(r"\b" + re.escape(name) + r"\([^)]*\)\s*\{", source)
    if not match:
        raise AssertionError("Missing function " + name)
    start, depth = match.end(), 1
    for cursor in range(start, len(source)):
        depth += (source[cursor] == "{") - (source[cursor] == "}")
        if depth == 0:
            return source[start:cursor]
    raise AssertionError("Unclosed function " + name)


class RenderWorkTests(unittest.TestCase):
    def test_exact_published_reference_bytes(self):
        receipt = json.loads((ROOT / "qa/fixtures/render_work_5ca9795.json").read_text())
        self.assertEqual(receipt["source_commit"], "5ca979591d8760753b10b6f8de190d0eee429306")
        expected = {
            "shaders/water.gdshader": "ccfa0e2cb133583756ac134862403c1b6893e419e223b025dea40803bb65f01f",
            "shaders/lake_sky.gdshaderinc": "183848b1f8fbf3b3bf181d5133c03da2fc7629f0b5a600df624b44b191976946",
            "game/rural_world.gd": "b63a1efb260ee2eb7260efe6dd216cacd03796e96904f7e86aabfbf5bf4871b8",
        }
        self.assertEqual({row["original"] for row in receipt["files"]}, set(expected))
        for row in receipt["files"]:
            self.assertEqual(row["sha256"], expected[row["original"]])
            self.assertEqual(hashlib.sha256((ROOT / row["fixture"]).read_bytes()).hexdigest(), row["sha256"])

    def test_sky_lighting_before_weather_scattering_is_retained(self):
        previous = (ROOT / "qa/fixtures/lake_sky_5ca9795.gdshaderinc").read_text()
        current = (ROOT / "shaders/lake_sky.gdshaderinc").read_text()
        old_body = body(previous, "lit_sky").replace("    vec4 land = ridge_sample(ray, reflection);\n", "")
        new_body = body(current, "lit_sky_prepared")
        start = "    bool below_horizon"
        old_end = "    return mix(color, horizon"
        new_end = "    if (weather_opacity > 0.0)"
        self.assertEqual(
            old_body[old_body.index(start):old_body.index(old_end)],
            new_body[new_body.index(start):new_body.index(new_end)],
        )
        self.assertIn("float weather_opacity = 0.0;", new_body)
        self.assertIn("if (weather_haze.a > 0.0)", new_body)
        self.assertIn("if (weather_opacity == 1.0)", new_body[:new_body.index(start)])
        self.assertIn("mix(color, weather_haze.rgb, weather_opacity)", new_body)

    def test_branched_lighting_and_sampling_contain_no_derivatives(self):
        source = (ROOT / "shaders/lake_sky.gdshaderinc").read_text()
        for name in ("lit_sky_prepared", "ridge_sample_lod"):
            self.assertIsNone(re.search(r"\b(?:dFdx|dFdy|fwidth|texture|textureProj|textureQueryLod)\s*\(", body(source, name)))
        code = body(source, "ridge_reflection_lod")
        self.assertIn("dFdx(uv)", code)
        self.assertIn("dFdy(uv)", code)
        self.assertIn("fract(dx.x + 0.5) - 0.5", code)
        self.assertIn("fract(dy.x + 0.5) - 0.5", code)

    def test_zero_weight_branch_precedes_only_derivative_free_work(self):
        code = body((ROOT / "shaders/water.gdshader").read_text(), "fragment")
        split = code.index("if (distant_weight > 0.0)")
        self.assertIn("float distant_lod = ridge_reflection_lod(distant_uv);", code[:split])
        self.assertIn("smoothstep(95.0, 205.0, distance_to_eye)", code[:split])
        self.assertIn("ALBEDO = color;", code[:split])
        self.assertIn("ridge_sample_lod(distant_folded, distant_uv, distant_lod)", code[split:])
        self.assertIn("lit_sky_prepared(distant_ray, vec3(0.0), true, distant_land)", code[split:])
        self.assertIsNone(re.search(r"\b(?:dFdx|dFdy|fwidth|lit_sky|ridge_sample|ridge_reflection_lod|texture)\s*\(", code[split:]))

    def test_water_surface_and_clear_air_operations_are_identical(self):
        previous = (ROOT / "qa/fixtures/water_5ca9795.gdshader").read_text()
        current = (ROOT / "shaders/water.gdshader").read_text()
        old_air = previous.index("    float air =")
        new_air = current.index("    // Clear weather")
        self.assertEqual(previous[:old_air], current[:new_air])
        old_clear = previous[old_air:previous.index("    // Blend to the same geometric horizon")]
        dry_branch = "if (mist == 0.0 && rain == 0.0) {"
        new_clear = current[current.index(dry_branch) + len(dry_branch):current.index("    } else {", new_air)]
        self.assertEqual(textwrap.dedent(old_clear).strip(), textwrap.dedent(new_clear).strip())


if __name__ == "__main__":
    unittest.main()
