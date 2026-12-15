#!/usr/bin/env python3
"""Static 10-bit night-band diagnosis and bounded dither evidence; no renderer."""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import re

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
REFERENCE_COMMIT = '97e6a8d45e1b158a74c1a3f31739caa68dc847d5'
REFERENCE_SHA256 = '1756a035b5ec122578e7ca1a5506cd6f3f2358252c90761f36ee3219ac138ddc'
HALF_BIN = 1.0 / 1023.0
SPEC = importlib.util.spec_from_file_location('night_star_evidence', ROOT / 'tools/night_sky_quality_probe.py')
STAR = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(STAR)


def pixel_noise(x, y):
    if type(x) is not int or type(y) is not int or min(x, y) < 0:
        raise ValueError('Nonnegative integer raster pixel required')
    seed = (x * 1973 + y * 9277 + 26699) & 0xffffffff
    seed = ((seed ^ (seed >> 11)) * 1103515245) & 0xffffffff
    seed = ((seed ^ (seed >> 15)) * 1664525) & 0xffffffff
    seed ^= seed >> 16
    return ((seed & 65535) / 65535.0 - .5) * (2.0 / 1023.0)


def filmic_srgb_level(stored_level, exposure=1.04):
    """Exact official4.6.3 filmic coefficients, white1, Mobile multiplier2."""
    def curve(value):
        return ((value * (.88 * value + .06) + .002)
                / (value * (.88 * value + .60) + .06)) - .01 / .30
    linear = curve((stored_level / 1023.0) * 2.0 * exposure) / curve(1.0)
    encoded = 12.92 * linear if linear < .0031308 else 1.055 * linear ** (1.0 / 2.4) - .055
    return round(encoded * 255.0)


def source_checks(root=ROOT):
    old_path = root / 'qa/night_sky_quality_stars_only.gdshaderinc'
    new_path = root / 'shaders/lake_sky.gdshaderinc'
    old, raw_new = old_path.read_text(), new_path.read_text()
    new = raw_new
    checks = [{'test': 'star-only before is exact accepted97e6 source',
               'passed': STAR.digest(old_path) == REFERENCE_SHA256}]
    try:
        new = STAR.normalize_authorized_weather(raw_new)
        checks.append({'test': 'weather compatibility is absent or exact authorized c670 normalization', 'passed': True})
    except ValueError:
        checks.append({'test': 'weather compatibility is absent or exact authorized c670 normalization', 'passed': False})
    protected = re.findall(r'\b(?:float|vec[234]|void)\s+(\w+)\s*\([^)]*\)\s*\{', old)
    for name in protected:
        if name != 'lit_sky':
            checks.append({'test': 'unchanged accepted helper ' + name,
                           'passed': STAR.body(old, name) == STAR.body(new, name)})
    checks.append({'test': 'original uniforms and texture bytes retained after exact weather-only normalization',
                   'passed': re.findall(r'^uniform[^\n]+', old, re.M) == re.findall(r'^uniform[^\n]+', new, re.M)
                   and all(STAR.panorama_contract((root / name).read_text()) if name == 'shaders/panorama.gdshader' else STAR.water_caller_contract((root / name).read_text()) if name == 'shaders/water.gdshader' else STAR.digest(root / name) == sha for name, sha in STAR.UNCHANGED.items())})
    dither = re.sub(r'//[^\n]*', '', STAR.body(raw_new, 'night_quantization_dither'))
    checks.append({'test': 'dither is static integer-only noise without texture or derivatives',
                   'passed': re.search(r'\b(?:TIME|texture|textureLod|dFdx|dFdy|fwidth|sin|cos)\b', dither) is None
                   and 'uvec2(floor(pixel))' in dither and '(2.0 / 1023.0)' in dither})
    ordinary = STAR.body(raw_new, 'lit_sky')
    checks.append({'test': 'only nonreflection upper night sky is perturbed',
                   'passed': 'if (!reflection && sky_state.x < 0.18 && ray.y > 0.0)' in ordinary
                   and '(1.0 - smoothstep(0.0, 0.18, sky_state.x)) * (1.0 - land.a)' in ordinary
                   and ordinary.count('night_quantization_dither(screen_pixel.xy)') == 1
                   and 'FRAGCOORD' not in ordinary
                   and 'vec3 lit_sky(vec3 ray, vec3 screen_pixel, bool reflection)' in new
                   and ordinary.rstrip().endswith('return lit_sky_filtered(ray, reflection, land, star_pixel_angle);')})
    checks.append({'test': 'prepared water call graph still excludes dither and derivatives',
                   'passed': all('night_quantization_dither' not in STAR.body(raw_new, name)
                                 and re.search(r'\b(?:dFdx|dFdy|fwidth|texture)\s*\(', STAR.body(raw_new, name)) is None
                                 for name in ('night_star_light', 'lit_sky_filtered', 'lit_sky_prepared'))})
    return checks


def distribution(width=512, height=288):
    values = [pixel_noise(x, y) for y in range(height) for x in range(width)]
    mean = math.fsum(values) / len(values)
    variance = math.fsum((v - mean) ** 2 for v in values) / len(values)
    return {'raster': [width, height], 'samples': len(values), 'minimum': min(values),
            'maximum': max(values), 'mean': mean, 'variance': variance,
            'expected_uniform_variance': HALF_BIN ** 2 / 3.0, 'half_stored_bin_scene_linear': HALF_BIN}


def row_evidence(path):
    path = Path(path)
    with Image.open(path) as source:
        image = source.convert('RGB')
        if image.size != (1280, 720):
            raise ValueError('The original1280x720 moon frame is required')
        points = [(x, 360) for x in list(range(340, 520)) + list(range(760, 900))]
        counts = Counter(value for at in points for value in image.getpixel(at))
    levels = [filmic_srgb_level(n) for n in range(128)]
    return {'path': str(path), 'sha256': STAR.digest(path), 'row': 360,
            'inclusive_x_ranges': [[340, 519], [760, 899]], 'samples': len(points),
            'component_counts': dict(sorted(counts.items())), 'all_components': sum(counts.values()),
            'exact_level_matches': sum(count for value, count in counts.items() if value in levels),
            'first22_predicted_levels': levels[:22],
            'scope': 'Descriptive original PNG samples and source-based10bit/filmic/sRGB prediction. Bilinear scaling and stars can create intermediate values; this is not a new render.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--moon-before', type=Path)
    parser.add_argument('--moon-after', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    checks = source_checks()
    report = {'passed': all(c['passed'] for c in checks), 'checks': checks,
              'reference_commit': REFERENCE_COMMIT, 'distribution': distribution(),
              'native_render_performed': False, 'original_image_diagnosis': {},
              'scope': 'Static source/math diagnosis and candidate guards only; actual shader compile, Mobile matched pairs and motion remain required.'}
    for key in ('moon_before', 'moon_after'):
        if getattr(args, key):
            report['original_image_diagnosis'][key] = row_evidence(getattr(args, key))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False, allow_nan=False) + '\n')
    print('OROM_NIGHT_SKY_DEBAND_STATIC_OK' if report['passed'] else 'OROM_NIGHT_SKY_DEBAND_STATIC_FAILED')
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
