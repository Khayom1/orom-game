#!/usr/bin/env python3
"""Read-only source/texture/math evidence for the night-star candidate.

This does not run Godot, synthesize a game screenshot, or approve appearance.
Optional PNG statistics always describe the original supplied image bytes.
"""
from __future__ import annotations

import argparse
from collections import deque
import hashlib
import json
import math
from pathlib import Path
import re

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BASELINE_COMMIT = '1cefb799ad4b6519b02ead0aded31d546c5cdf31'
BASELINE_SHADER_SHA256 = '1fa4396bbf7d20f185cdc663c5e8a7f09539c767d4abac2aadf3e39cff7c91c3'
FIELD_SHA256 = '511e6d5e5e104d9ca6cf0fb712795b336d3cbee31c4b5359b23af4d04399bd89'
UNCHANGED = {
    'shaders/panorama.gdshader': 'bb735066795321723305d71d3cb85eb342e47c0abbc77a316613858566d074ac',
    'shaders/water.gdshader': '920863e89024aca4b34e1d30e51307053036f5c3849d84540a71889d06149c3b',
    'tools/cloud_field.py': '0cab9a9fb094a4411ee9cadceb57d623ee87624a7eaec2084e5a2b16e6b835c5',
    'assets/surfaces/cloud_field.png': FIELD_SHA256,
}
OLD_STAR = '''        vec2 sphere = panorama_uv(ray) * vec2(2.0, 1.0);
        float dots = textureLod(field, sphere * 1.6, 0.0).b;
        color += vec3(0.65, 0.79, 1.0) * smoothstep(0.898, 0.999, dots)
'''
NEW_STAR = '''        color += night_star_light(ray, star_pixel_angle)
'''


# Exact, separately reviewed weather-only follow-up to c670. This is a narrow
# compatibility adapter for existing night regression guards, not optical
# approval and never permission to rewrite their immutable source fixtures.
WEATHER_INCLUDE_SHA256 = '50fea1d714e28db26fbfda02896e3aa24ad3e105a55fd49280bf1cdaafabd422'
WEATHER_NORMALIZED_C670_SHA256 = '28c6ce09eef6c934b888df9a6ad7e5668dcc112f295873d889e0b0960901055c'
WEATHER_UNIFORM_BLOCK = """// Already linear: RGB matches Environment fog scattering; A is weather-only
// exponential opacity at the authored horizon. Zero preserves every clear ray.
uniform vec4 weather_haze = vec4(0.0);
"""
WEATHER_OLD_RETURN = '    return mix(color, horizon * 0.8, mist * (1.0 - smoothstep(0.0, 0.63, y)));'
WEATHER_NEW_RETURN = '    return mix(color, weather_haze.rgb, weather_haze.a);'


def normalize_authorized_weather(source):
    """Reverse only the exact authorized weather patch for night comparisons.

    Raw-source derivative/caller checks and independent weather optical/clear
    image gates remain required. All unrelated bytes must reconstruct c670.
    """
    if 'weather_haze' not in source:
        return source
    if (hashlib.sha256(source.encode('utf-8')).hexdigest() != WEATHER_INCLUDE_SHA256
            or source.count(WEATHER_UNIFORM_BLOCK) != 1
            or source.count(WEATHER_NEW_RETURN) != 1
            or source.count('weather_haze') != 3
            or WEATHER_OLD_RETURN in source):
        raise ValueError('Weather compatibility requires the exact authorized uniform/final-mix patch')
    normalized = source.replace(WEATHER_UNIFORM_BLOCK, '', 1).replace(WEATHER_NEW_RETURN, WEATHER_OLD_RETURN, 1)
    if hashlib.sha256(normalized.encode('utf-8')).hexdigest() != WEATHER_NORMALIZED_C670_SHA256:
        raise ValueError('Weather normalization changed an unrelated c670 byte')
    return normalized


# Exact approved surface-to-eye water correction after weather20b. The whole
# caller must reverse to the original immutable c670 bytes; no broad stripping.
WATER_AIR_SHA256 = 'b41544b21d79e32f93c811703aec39e213bfb0b3e1d0e8c913eea5ad80f150fd'
WATER_AIR_BEFORE = '    float air = 1.0 - exp(-distance_to_eye * (0.0018 + mist * 0.061 + rain * 0.011));\n    color = mix(color, lake_horizon() * 0.79, air);\n'
WATER_AIR_AFTER = '    // Clear weather retains the original operation order and skips all\n    // weather blending. Both controls are constant across the water draw.\n    if (mist == 0.0 && rain == 0.0) {\n        float air = 1.0 - exp(-distance_to_eye * (0.0018 + mist * 0.061 + rain * 0.011));\n        color = mix(color, lake_horizon() * 0.79, air);\n    } else {\n        float clear_air = 1.0 - exp(-distance_to_eye * 0.0018);\n        color = mix(color, lake_horizon() * 0.79, clear_air);\n        if (weather_haze.a > 0.0) {\n            float weather_extinction = max(0.0, mist * 0.071 + rain * 0.012);\n            float weather_air = 1.0 - exp(-distance_to_eye * weather_extinction);\n            color = mix(color, weather_haze.rgb, weather_air);\n        }\n    }\n'

def normalize_authorized_water_air(source):
    original_sha = UNCHANGED['shaders/water.gdshader']
    digest_value = hashlib.sha256(source.encode('utf-8')).hexdigest()
    if digest_value == original_sha:
        return source
    if (digest_value != WATER_AIR_SHA256 or source.count(WATER_AIR_AFTER) != 1
            or WATER_AIR_BEFORE in source):
        raise ValueError('Water compatibility requires the exact authorized clear-air/weather-only patch')
    normalized = source.replace(WATER_AIR_AFTER, WATER_AIR_BEFORE, 1)
    if hashlib.sha256(normalized.encode('utf-8')).hexdigest() != original_sha:
        raise ValueError('Water normalization changed an unrelated c670 caller byte')
    return normalized

def water_caller_contract(source):
    try:
        normalized = normalize_authorized_water_air(source)
    except ValueError:
        return False
    return hashlib.sha256(normalized.encode('utf-8')).hexdigest() == UNCHANGED['shaders/water.gdshader']


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def body(source, name):
    match = re.search(r'\b(?:float|vec[234]|void)\s+' + re.escape(name) + r'\s*\([^)]*\)\s*\{', source)
    if not match:
        raise ValueError('Missing shader function ' + name)
    start = match.end()
    depth = 1
    for index in range(start, len(source)):
        depth += (source[index] == '{') - (source[index] == '}')
        if depth == 0:
            return source[start:index]
    raise ValueError('Unterminated shader function ' + name)


def panorama_contract(source):
    # The native failure proved fragment builtins are entry-point scoped.
    # Accept only the one authorized caller substitution, never other lighting
    # or cubemap edits. The original unchanged source remains accepted too.
    original = 'lit_sky(EYEDIR, vec3(0.0), false)'
    explicit = 'lit_sky(EYEDIR, vec3(FRAGCOORD.xy, 0.0), false)'
    if explicit in source:
        if source.count(explicit) != 1 or original in source:
            return False
        source = source.replace(explicit, original)
    return hashlib.sha256(source.encode('utf-8')).hexdigest() == UNCHANGED['shaders/panorama.gdshader']


def source_checks(root=ROOT):
    old_path = root / 'qa/night_sky_quality_before.gdshaderinc'
    new_path = root / 'shaders/lake_sky.gdshaderinc'
    old, raw_new = old_path.read_text(), new_path.read_text()
    new = raw_new
    checks = []
    def check(name, result):
        checks.append({'test': name, 'passed': bool(result)})
    try:
        new = normalize_authorized_weather(raw_new)
        check('weather compatibility is absent or exact authorized c670 normalization', True)
    except ValueError:
        check('weather compatibility is absent or exact authorized c670 normalization', False)
    check('before include is exact source16', digest(old_path) == BASELINE_SHADER_SHA256)
    for name, expected in UNCHANGED.items():
        if name == 'shaders/panorama.gdshader':
            check('panorama preserves exact baseline apart from explicit pixel argument', panorama_contract((root / name).read_text()))
        elif name == 'shaders/water.gdshader':
            check('water caller preserves exact baseline apart from approved surface air', water_caller_contract((root / name).read_text()))
        else:
            check('unchanged ' + name, digest(root / name) == expected)
    for name in ('panorama_uv', 'landscape_light', 'lake_horizon', 'ridge_uv', 'ridge_reflection_lod', 'ridge_sample_lod', 'ridge_sample'):
        check('unchanged shared helper ' + name, body(old, name) == body(new, name))
    old_body, new_body = body(old, 'lit_sky_prepared'), body(new, 'lit_sky_filtered')
    check('original moon/cloud/terrain/day retained after exact weather-only normalization', old_body.count(OLD_STAR) == 1
          and new_body.count(NEW_STAR) == 1
          and old_body.replace(OLD_STAR, '') == new_body.replace(NEW_STAR, ''))
    for name in ('night_star_light', 'lit_sky_filtered', 'lit_sky_prepared'):
        value = re.sub(r'//[^\n]*', '', body(raw_new, name))
        check(name + ' remains derivative-free and explicit-LOD',
              re.search(r'\b(?:dFdx|dFdy|fwidth|texture)\s*\(', value) is None)
    check('prepared signature and ordinary argument types and arity preserved',
          'vec3 lit_sky_prepared(vec3 ray, vec3 texel, bool reflection, vec4 land)' in new
          and re.findall(r'^vec3 lit_sky\([^\n]+\)', new, re.M) in (
              ['vec3 lit_sky(vec3 ray, vec3 texel, bool reflection)'],
              ['vec3 lit_sky(vec3 ray, vec3 screen_pixel, bool reflection)']))
    ordinary = body(raw_new, 'lit_sky')
    check('pixel footprint is in the uniform nonreflection night branch',
          'if (!reflection && sky_state.x < 0.66)' in ordinary
          and ordinary.count('dFdx(ray)') == 1 and ordinary.count('dFdy(ray)') == 1
          and ordinary.index('dFdx(ray)') < ordinary.index('return lit_sky_filtered'))
    star = body(raw_new, 'night_star_light')
    check('one original grain lookup, no time or texture replacement',
          star.count('textureLod(') == 1 and 'TIME' not in star
          and 'textureLod(field, seed_uv, 0.0).b' in star)
    return checks


def mixed_values(x, y, face):
    seed = (x * 1973 + y * 9277 + (face + 1) * 26699) & 0xffffffff
    seed = ((seed ^ (seed >> 11)) * 1103515245) & 0xffffffff
    seed = ((seed ^ (seed >> 15)) * 1664525) & 0xffffffff
    seed ^= seed >> 16
    return tuple(((seed >> shift) & 1023) / 1023.0 for shift in (0, 10, 20))


def star_direction(x, y, face, random):
    a = ((x + .22 + .56 * random[0]) / 128.0) * 2.0 - 1.0
    b = ((y + .22 + .56 * random[1]) / 128.0) * 2.0 - 1.0
    vector = ((1.0 if face == 0 else -1.0), b, a) if face < 2 else (
        (a, (1.0 if face == 2 else -1.0), b) if face < 4 else (a, b, (1.0 if face == 4 else -1.0)))
    length = math.sqrt(sum(value * value for value in vector))
    return tuple(value / length for value in vector)


def analytic_profile(radius, footprint, distance):
    if radius <= 0 or footprint < 0 or distance < 0 or not all(math.isfinite(v) for v in (radius, footprint, distance)):
        raise ValueError('Finite nonnegative angular inputs required')
    variance = radius * radius + max(footprint * footprint, 1e-10) * .22
    return math.exp(-1.8 * distance * distance / variance) * radius * radius / variance


def field_evidence(root=ROOT):
    path = root / 'assets/surfaces/cloud_field.png'
    with Image.open(path) as image:
        blue = image.convert('RGB').getchannel('B')
        width, height = blue.size
        pixels = blue.load()
        histogram = blue.histogram()
        selected = []
        for face in range(6):
            for y in range(128):
                for x in range(128):
                    if pixels[(x + face * 67) % width, (y + face * 137) % height] / 255.0 < .975:
                        continue
                    random = mixed_values(x, y, face)
                    direction = star_direction(x, y, face, random)
                    selected.append({'cell': [x, y, face], 'direction': direction,
                                     'radius_radians': .00032 * (1.0 - random[2]) + .00070 * random[2],
                                     'magnitude_linear': .08 + .48 * random[2] ** 4})
    upper = [row for row in selected if row['direction'][1] > 0]
    magnitudes = sorted(row['magnitude_linear'] for row in upper)
    return {'texture_sha256': digest(path), 'dimensions': [width, height],
            'blue_histogram': histogram, 'old_above_0_898_texels': sum(histogram[math.floor(.898 * 255.0) + 1:]),
            'new_seed_candidates_whole_sphere': len(selected), 'new_seed_candidates_upper_hemisphere': len(upper),
            'magnitude_median_linear': magnitudes[len(magnitudes) // 2],
            'magnitude_max_linear': max(magnitudes), 'selected': selected,
            'scope': 'Static original-texture seed/analytic data; not a rendered star count or visibility proof.'}


def image_evidence(path):
    path = Path(path)
    with Image.open(path) as source:
        image = source.convert('RGB')
        width, height = image.size
        limit = int(height * .53)
        pixels = image.load()
        points = {(x, y) for y in range(limit) for x in range(width)
                  if pixels[x, y][0] >= 110 and pixels[x, y][1] >= 130 and pixels[x, y][2] >= 155}
    original_count = len(points)
    components = []
    while points:
        start = points.pop(); queue = deque([start]); component = [start]
        while queue:
            x, y = queue.popleft()
            for dx, dy in ((-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)):
                at = (x + dx, y + dy)
                if at in points:
                    points.remove(at); queue.append(at); component.append(at)
        xs, ys = zip(*component)
        components.append({'pixels': len(component), 'width': max(xs)-min(xs)+1, 'height': max(ys)-min(ys)+1})
    return {'path': str(path), 'sha256': digest(path), 'dimensions': [width, height],
            'region': {'y_min': 0, 'y_max_exclusive': limit}, 'rgb_thresholds': [110, 130, 155],
            'bright_pixels': original_count, 'bright_components': len(components),
            'components_area_at_least_4': sum(row['pixels'] >= 4 for row in components),
            'components_span_at_least_4': sum(max(row['width'], row['height']) >= 4 for row in components),
            'maximum_component_pixels': max((row['pixels'] for row in components), default=0),
            'scope': 'Descriptive threshold components of the supplied original image; clouds/moon may contribute. No automatic artistic approval.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--before', type=Path)
    parser.add_argument('--after', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    checks = source_checks()
    field = field_evidence()
    field.pop('selected')
    report = {'passed': all(row['passed'] for row in checks), 'baseline_commit': BASELINE_COMMIT,
              'checks': checks, 'field': field, 'images': {}, 'native_render_performed': False,
              'scope': 'Static source/texture/math review only. Actual Mobile before/after remains required.'}
    for key in ('before', 'after'):
        if getattr(args, key) is not None:
            report['images'][key] = image_evidence(getattr(args, key))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2, allow_nan=False) + '\n')
    print('OROM_NIGHT_SKY_QUALITY_STATIC_OK' if report['passed'] else 'OROM_NIGHT_SKY_QUALITY_STATIC_FAILED')
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
