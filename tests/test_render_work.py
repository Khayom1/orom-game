"""Protect exact reference bytes and derivative-safe water control flow.

Actual shader compilation/pixel equivalence is a separate required Mobile gate.
"""
from pathlib import Path
import hashlib
import json
import re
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

    def test_weather_lighting_math_is_retained_around_explicit_star_revision(self):
        previous = (ROOT / "qa/fixtures/lake_sky_5ca9795.gdshaderinc").read_text()
        current = (ROOT / "shaders/lake_sky.gdshaderinc").read_text()
        old_body = body(previous, "lit_sky").replace("    vec4 land = ridge_sample(ray, reflection);\n", "")
        # Stars intentionally changed after the original water optimization.
        # Permit only these exact star-source lines to differ; every remaining
        # day/cloud/moon/fog/land/reflection operation must still match bytewise.
        old_star = ("        vec2 sphere = panorama_uv(ray) * vec2(2.0, 1.0);\n"
                    "        float dots = textureLod(field, sphere * 1.6, 0.0).b;\n"
                    "        color += vec3(0.65, 0.79, 1.0) * smoothstep(0.898, 0.999, dots)\n")
        new_star = "        color += night_star_light(ray, star_pixel_angle)\n"
        revised = body(current, "lit_sky_filtered")
        # The reviewed weather pass moved the haze calculation into a uniform.
        old_haze = 'return mix(color, horizon * 0.8, mist * (1.0 - smoothstep(0.0, 0.63, y)));'
        new_haze = 'return mix(color, weather_haze.rgb, weather_haze.a);'
        self.assertEqual(revised.count(new_haze), 1)
        revised = revised.replace(new_haze, old_haze)
        self.assertEqual(old_body.count(old_star), 1)
        self.assertEqual(revised.count(new_star), 1)
        self.assertEqual(old_body.replace(old_star, ""), revised.replace(new_star, ""))
        self.assertEqual(body(current, "lit_sky_prepared").strip(),
                         "return lit_sky_filtered(ray, reflection, land, 0.0);")

    def test_branched_lighting_and_sampling_contain_no_derivatives(self):
        source = (ROOT / "shaders/lake_sky.gdshaderinc").read_text()
        for name in ("lit_sky_prepared", "lit_sky_filtered", "night_star_light", "ridge_sample_lod"):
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

    def test_all_prior_water_operations_are_identical(self):
        previous = (ROOT / "qa/fixtures/water_5ca9795.gdshader").read_text()
        current = (ROOT / "shaders/water.gdshader").read_text()
        marker = "    // Blend to the same geometric horizon"
        # Pin the entire weather branch added by 7130145, then compare the
        # original clear-air path and every surrounding operation bytewise.
        weather = """    // Clear weather retains the original operation order and skips all
    // weather blending. Both controls are constant across the water draw.
    if (mist == 0.0 && rain == 0.0) {
        float air = 1.0 - exp(-distance_to_eye * (0.0018 + mist * 0.061 + rain * 0.011));
        color = mix(color, lake_horizon() * 0.79, air);
    } else {
        float clear_air = 1.0 - exp(-distance_to_eye * 0.0018);
        color = mix(color, lake_horizon() * 0.79, clear_air);
        if (weather_haze.a > 0.0) {
            float weather_extinction = max(0.0, mist * 0.071 + rain * 0.012);
            float weather_air = 1.0 - exp(-distance_to_eye * weather_extinction);
            color = mix(color, weather_haze.rgb, weather_air);
        }
    }
"""
        self.assertEqual(current.count(weather), 1)
        clear = weather.split('rain == 0.0) {\n')[1].split('    } else {')[0]
        clear = ''.join(line[4:] for line in clear.splitlines(keepends=True))
        self.assertEqual(previous.split(marker)[0], current.replace(weather, clear).split(marker)[0])


if __name__ == "__main__":
    unittest.main()
