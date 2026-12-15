#!/usr/bin/env python3
"""Original, font-free instrument artwork; no manufacturer images or badges.

The generated SVG is the actual shared in-world texture, not a concept image.
All numerals/unit lettering are original vector paths. Geometry/code retain the
repository code licence; the resulting dial artwork is dedicated to CC0-1.0.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import re

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/vehicles/instruments"
SOURCES = ("tools/cabin_quality_assets.py", "tools/cabin_quality_model_patch.py", "tools/build_vehicle.py", "tools/build_rural_pickup.py", "game/vehicle_instruments.gd")
WIDTH, HEIGHT = 512, 256
START_DEGREES, SWEEP_DEGREES = 215.0, 250.0
SPEED_MAX_KPH, RPM_MAX = 120.0, 6000.0

# Authored monoline outlines, six units wide by eight units high. These are
# deliberately actual paths, so export never depends on an installed font.
GLYPHS = {
    "0": "M3 0 C0 0 0 2 0 4 C0 6 0 8 3 8 C6 8 6 6 6 4 C6 2 6 0 3 0 Z",
    "1": "M1 2 L3 0 L3 8 M1 8 H5",
    "2": "M0 2 C0 -1 6 -1 6 2 C6 4 1 5 0 8 H6",
    "3": "M0 1 C2 -1 6 0 6 2 C6 4 3 4 2 4 C4 4 6 4 6 6 C6 9 2 9 0 7",
    "4": "M5 8 V0 L0 5 H6",
    "5": "M6 0 H0 V4 C2 3 6 3 6 6 C6 9 2 9 0 7",
    "6": "M5 0 C1 0 0 2 0 5 C0 9 6 9 6 6 C6 3 1 3 0 5",
    "7": "M0 0 H6 L2 8",
    "8": "M3 0 C-1 0 -1 4 3 4 C7 4 7 8 3 8 C-1 8 -1 4 3 4 C7 4 7 0 3 0 Z",
    "9": "M1 8 C5 8 6 6 6 3 C6 -1 0 -1 0 2 C0 5 5 5 6 3",
    "k": "M0 0 V8 M5 3 L0 6 M2 5 L6 8",
    "m": "M0 8 V3 M0 4 C1 2 3 2 3 4 V8 M3 4 C4 2 6 2 6 4 V8",
    "/": "M0 8 L6 0",
    "h": "M0 0 V8 M0 4 C2 2 6 2 6 5 V8",
    "R": "M0 8 V0 H3 C7 0 7 4 3 4 H0 M3 4 L6 8",
    "P": "M0 8 V0 H3 C7 0 7 4 3 4 H0",
    "M": "M0 8 V0 L3 4 L6 0 V8",
    "×": "M1 2 L5 6 M5 2 L1 6",
}


def angle(value: float, maximum: float) -> float:
    return math.radians(START_DEGREES - min(max(value / maximum, 0.0), 1.0) * SWEEP_DEGREES)


def point(cx: float, radius: float, value: float, maximum: float) -> tuple[float, float]:
    a = angle(value, maximum)
    return cx + math.cos(a) * radius, 128.0 - math.sin(a) * radius


def lettering(text: str, x: float, y: float, height: float, color: str = "#d9d8cc") -> str:
    scale = height / 8.0
    width = (len(text) * 8.0 - 2.0) * scale
    children = []
    for i, char in enumerate(text):
        children.append(f'<path d="{GLYPHS[char]}" transform="translate({i * 8} 0)"/>')
    return (f'<g aria-label="{text}" transform="translate({x-width/2:.4f} {y-height/2:.4f}) scale({scale:.4f})" '
            f'fill="none" stroke="{color}" stroke-width=".88" stroke-linecap="round" '
            f'stroke-linejoin="round">' + "".join(children) + '</g>')


def artwork() -> str:
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{HEIGHT}" viewBox="0 0 {WIDTH} {HEIGHT}">',
             '<!-- Original OROM calibrated dials, CC0-1.0; no external font or image. -->',
             '<rect width="512" height="256" fill="#11171a"/>']
    for cx, maximum, step, major, unit in [(128., SPEED_MAX_KPH, 5., 20., "km/h"),
                                          (384., RPM_MAX, 200., 1000., "RPM")]:
        parts.append(f'<circle cx="{cx}" cy="128" r="117" fill="#11171a" stroke="#394246" stroke-width="1.2"/>')
        # The red sector starts at the simulation's4800RPM limiter. It is an
        # instrument marking, not an additional powertrain rule.
        if unit == "RPM":
            points = [point(cx, 110, 4800+i*40, maximum) for i in range(31)]
            coords = " ".join(f'{x:.3f},{y:.3f}' for x,y in points)
            parts.append(f'<polyline points="{coords}" fill="none" stroke="#aa6253" stroke-width="3"/>')
        for i in range(round(maximum / step) + 1):
            value = i * step
            main = math.isclose(value % major, 0, abs_tol=1e-7)
            a, b = point(cx, 91 if main else 101, value, maximum), point(cx, 110, value, maximum)
            color = "#c47d6a" if unit == "RPM" and value >= 4800 else "#dcdbce"
            parts.append(f'<path d="M{a[0]:.3f} {a[1]:.3f} L{b[0]:.3f} {b[1]:.3f}" '
                         f'stroke="{color}" stroke-width="{2.3 if main else 1.05}" stroke-linecap="round"/>')
            if main:
                x, y = point(cx, 72, value, maximum)
                label = str(int(value if unit == "km/h" else value / 1000))
                parts.append(lettering(label, x, y, 16))
        parts.append(lettering(unit, cx, 163, 10.5, "#aebbb9"))
        if unit == "RPM":
            parts.append(lettering("×1000", cx, 181, 9, "#aebbb9"))
    parts.append('</svg>')
    return "\n".join(parts) + "\n"


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def manifest() -> dict:
    data = artwork().encode()
    return {
        "asset": "OROM original calibrated vehicle dial artwork",
        "license": "CC0-1.0", "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
        "source": "tools/cabin_quality_assets.py", "file": "dial_faces.svg",
        "sha256": digest(data), "bytes": len(data), "size_px": [WIDTH, HEIGHT],
        "uncompressed_rgba_mip_budget_bytes": sum(max(1, WIDTH >> level) * max(1, HEIGHT >> level) * 4
                                                   for level in range(max(WIDTH, HEIGHT).bit_length())),
        "calibration": {"speed_max_kph": SPEED_MAX_KPH, "rpm_max": RPM_MAX,
                        "start_angle_degrees_from_positive_x": START_DEGREES, "clockwise_sweep_degrees": SWEEP_DEGREES},
        "provenance": "Original vector paths and numeral/unit outlines. No fonts, external images or manufacturer geometry. Code retains repository licence; generated artwork CC0.",
        "scope": "Speed and engineRPM from existing simulation only. No invented fuel, odometer, temperature or working mirror.",
        "sources": {p: digest((ROOT/p).read_bytes()) for p in SOURCES},
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--configure-import", action="store_true",
                      help="Enable mipmaps only for the generated instrument atlas after initial Godot import")
    args = parser.parse_args()
    if args.configure_import:
        path = OUT/'dial_faces.svg.import'
        text = path.read_text(encoding='utf-8')
        updated,count = re.subn(r'^mipmaps/generate=(?:true|false)$',
                               'mipmaps/generate=true',text,flags=re.M)
        if count!=1:
            raise ValueError('Expected exactly one generated atlas mipmap import option')
        path.write_text(updated,encoding='utf-8')
        print('Configured instrument atlas mipmaps; run the ordinary Godot reimport next')
        return 0
    expected = manifest()
    if args.check:
        if (OUT/'dial_faces.svg').read_bytes() != artwork().encode():
            raise ValueError('Generated instrument artwork differs from its source')
        if json.loads((OUT/'manifest.json').read_text()) != expected:
            raise ValueError('Instrument provenance or source hash differs')
        print('OROM_CABIN_ASSETS_OK', json.dumps({'bytes': expected['bytes'], 'size_px': expected['size_px']}))
    else:
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT/'dial_faces.svg').write_text(artwork(), encoding='utf-8')
        (OUT/'manifest.json').write_text(json.dumps(expected, indent=2, ensure_ascii=False)+'\n', encoding='utf-8')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
