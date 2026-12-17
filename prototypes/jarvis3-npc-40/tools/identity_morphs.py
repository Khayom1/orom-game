#!/usr/bin/env python3
"""OROM: compile candidate facial modifiers; compare *geometry* in a common reference pose.

This offline tool produces neither a character nor a claim of visual approval. The
neutral template isolates shape changes from body, expression, material and age.
Run without --actor for a reproducible roster-wide stress test. Python 3.10+.
"""
import argparse
import hashlib
import itertools
import json
import math
from pathlib import Path
import re
import statistics
import sys


HERE = Path(__file__).resolve().parent
BASE_SHA = "8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c"
ROSTER_SHA = "032b4e2aaeddbec92935782b02f29fb26b42d2986d0a6136bb7e9a0e8555eb07"
# Manually selected zero-based hm08 skin vertices, not helpers. Keep the same
# anatomical correspondence after export; indices in a GLB are NOT OBJ indices.
ZONES = {
    "brow": (244, 11802, 5190, 11843, 5234, 7003, 230, 6999, 225, 227),
    "orbit": (6879, 95, 6803, 19, 11465, 4847, 6826, 42, 6917, 139),
    "cheek": (11788, 5176, 11677, 5060, 11764, 5150, 11765, 5151),
    "nose": (133, 5063, 11864, 5256, 5054, 7063, 296, 7088, 326, 11944, 5341),
    "mouth": (7219, 460, 7138, 378, 495, 7235, 480, 11785, 5173),
    "jaw": (11849, 5240, 11902, 5297, 11821, 5210, 5162, 11831, 5221, 5296),
}
IDS = tuple(itertools.chain.from_iterable(ZONES.values()))
ANCHOR = {v: i for i, v in enumerate(IDS)}
# Review threshold, not a perceptual guarantee: RMS difference, expressed in
# units of the RMS pair length. The same frozen policy is applied to exports.
REVIEW = 0.014
MAX_ATTEMPTS = 192
TARGET_SHA = "0b354117d671a40247732e870c8014f3e0598e402c79b22043e89fa6751b9283"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def key(raw):
    return json.dumps(raw, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()


def roster(path):
    raw = path.read_bytes()
    # Exact source snapshot: never silently relabel character IDs on a new roster.
    require(digest(raw) == ROSTER_SHA, "the approved opaque 40-household roster has changed")
    rows = sorted(json.loads(raw)["rows"], key=lambda r: r["actor_id"])
    ids = [r["actor_id"] for r in rows]
    require(len(set(ids)) == len(rows) == 159 and len({i[:3] for i in ids}) == 40,
            "invalid or duplicate slots")
    return rows


def signature(points):
    """Order-aware measurement invariant to translation, rotation, reflection and uniform scale."""
    require(len(points) == len(IDS) and all(len(p) == 3 and all(map(math.isfinite, p)) for p in points),
            "expected 58 finite XYZ markers")
    lengths = tuple(math.dist(a, b) for a, b in itertools.combinations(points, 2))
    rms = math.hypot(*lengths) / math.sqrt(len(lengths))
    require(math.isfinite(rms) and rms > 0 and min(lengths) > rms * 1e-6, "degenerate landmarks")
    return tuple(x / rms for x in lengths)


def distance(a, b):
    return math.dist(a, b) / math.sqrt(len(a))


def compare(geometries):
    values, flagged = [], []
    for (a, p), (b, q) in itertools.combinations(sorted(geometries.items()), 2):
        d = distance(p, q)
        values.append(d)
        if d < REVIEW:
            flagged.append({"pair": [a, b], "rms": round(d, 7),
                            "reason": "same_landmark_shape" if d <= 1e-5 else "near_landmark_shape"})
    return {
        "pairs": len(values), "review_below": REVIEW,
        "minimum_rms": round(min(values), 7) if values else None,
        "median_rms": round(statistics.median(values), 7) if values else None,
        "flags": flagged,
    }


def base_mesh(data):
    raw = (data / "3dobjs/base.obj").read_bytes()
    require(digest(raw) == BASE_SHA, "hm08 base.obj checksum mismatch")
    return raw.decode().splitlines()


class Stencil:
    """Sparse read-only target accumulator for a facial patch and selected markers."""
    def __init__(self, data):
        self.data, self.rows, self.hashes = data, {}, {}
        obj = base_mesh(data)
        v = [tuple(map(float, line.split()[1:4])) for line in obj if line.startswith("v ")]
        self.base = [v[i] for i in IDS]
        self.patch = {i: p for i, p in enumerate(v) if p[1] > 6.13 and p[2] > .78}
        self.triangles, self.skin_deltas = [], {}
        group = None
        for line in obj:
            if line.startswith('g '):
                group = line[2:]
            if group == 'body' and line.startswith('f '):
                f = [int(t.split('/')[0])-1 for t in line.split()[1:]]
                for j in range(1, len(f)-1):
                    tri = f[0], f[j], f[j+1]
                    if all(k in self.patch for k in tri):
                        n = normal(*(v[k] for k in tri))
                        self.triangles.append((*tri, n, math.hypot(*n)))
        require(len(self.triangles) == 5860, 'unexpected hm08 face topology')

    def load(self, name):
        if name not in self.rows:
            require(re.fullmatch(r"(head|forehead|chin|cheek|eyebrows|eyes|nose|mouth|ears|asym)/[a-z0-9-]+", name)
                    and not name.startswith("asym/asymm-"), "expected a facial target name")
            path = self.data / "targets" / (name + ".target")
            require(path.resolve().is_relative_to((self.data / "targets").resolve()), "target outside data")
            raw = path.read_bytes()
            require(b"explicitly released as CC0" in raw[:300] and b"basemesh hm08" in raw[:1500],
                    f"unverified source: {name}")
            self.hashes[name] = digest(raw)
            changes, patch = [], []
            for line in raw.splitlines():
                if not line.strip() or line.startswith(b"#"):
                    continue
                idx, x, y, z = line.split()
                i = int(idx)
                if i in self.patch:
                    d = float(x), float(y), float(z)
                    patch.append((i, *d))
                    if i in ANCHOR:
                        changes.append((ANCHOR[i], *d))
            self.rows[name] = changes
            self.skin_deltas[name] = patch
        return self.rows[name]

    def apply(self, coefficients):
        v = [list(p) for p in self.base]
        for name, w in sorted(coefficients.items()):
            require(type(w) in (int, float) and 0 < w <= .55, "facial weight outside authoring limit")
            for i, x, y, z in self.load(name):
                p = v[i]
                p[0] += x * w
                p[1] += y * w
                p[2] += z * w
        return v

    def surface(self, coefficients):
        """Compare the trial patch with neutral triangles. Not a collision or pose test."""
        v = {i: list(p) for i, p in self.patch.items()}
        for name, w in sorted(coefficients.items()):
            for i, x, y, z in self.skin_deltas[name]:
                p = v[i]
                p[0] += x * w
                p[1] += y * w
                p[2] += z * w
        max_move = max(math.dist(v[i], p) for i, p in self.patch.items())
        min_cos, min_area, max_area = 1, 1, 1
        for a, b, c, (x, y, z), base in self.triangles:
            i, j, k = normal(v[a], v[b], v[c])
            area = math.hypot(i, j, k)
            if not .45 * base <= area <= 2.25 * base:
                return None
            cos = (i*x + j*y + k*z) / (base * area)
            if cos < .70:
                return None
            min_cos = min(min_cos, cos)
            min_area = min(min_area, area/base)
            max_area = max(max_area, area/base)
        return min_cos, min_area, max_area, max_move


def normal(a, b, c):
    x, y, z = b[0]-a[0], b[1]-a[1], b[2]-a[2]
    u, v, w = c[0]-a[0], c[1]-a[1], c[2]-a[2]
    return y*w-z*v, z*u-x*w, x*v-y*u


# Counterbalanced pairs. Each row is a *geometric* control with a conservative
# bound, not a material/color choice. A single sign is active per control.
AXES = (
    ("head/head-fat", .30), ("head/head-scale-horiz", .17),
    ("head/head-scale-vert", .105), ("forehead/forehead-temple", .32),
    ("chin/chin-bones", .31), ("chin/chin-width", .44),
    ("chin/chin-height", .19), ("chin/chin-prominent", .32),
    ("chin/chin-cleft", .21), ("cheek/{}-cheek-bones", .43),
    ("cheek/{}-cheek-inner", .32), ("cheek/{}-cheek-volume", .32),
    ("eyes/{}-eye-bag", .23), ("nose/nose-width1", .40), ("nose/nose-width2", .35),
    ("nose/nose-scale-depth", .36), ("nose/nose-scale-vert", .38),
    ("nose/nose-nostrils-width", .4), ("nose/nose-flaring", .22),
    ("mouth/mouth-scale-horiz", .44), ("mouth/mouth-scale-vert", .26),
    ("mouth/mouth-cupidsbow", .30), ("mouth/mouth-lowerlip-volume", .29),
    ("mouth/mouth-upperlip-height", .23), ("ears/{}-ear-lobe", .34),
    ("ears/{}-ear-scale", .19),
    ("cheek/{}-cheek-trans", .27, "down", "up"),
    ("eyebrows/eyebrows-trans", .18, "backward", "forward"),
    ("eyebrows/eyebrows-angle", .16, "down", "up"),
    ("eyes/{}-eye-corner1", .23, "down", "up"),
    ("eyes/{}-eye-eyefold", .21, "down", "up"),
    ("eyes/{}-eye-trans", .26, "in", "out"),
    ("nose/nose-point", .14, "down", "up"),
    ("nose/nose-curve", .37, "concave", "convex"),
    ("mouth/mouth-trans", .26, "down", "up"),
    ("asym/asym-jaw-1", .24, "l", "r"), ("asym/asym-mouth-1", .27, "l", "r"),
    ("asym/asym-nose-1", .22, "l", "r"), ("asym/asym-brown-1", .16, "l", "r"),
)
OUTLINES = ("diamond", "invertedtriangular", "oval", "rectangular", "round", "square", "triangular")


def candidate(row, attempt):
    """Slot-based design trials. Never infer gender, ethnicity or biology from a household."""
    actor = row["actor_id"]
    scale = {"child": .75, "adolescent": .88, "adult": 1, "elder": 1}[row["age_band"]]
    # Domain separation means edits to one slider do not scramble the other control draws.
    def unit(name):
        h = hashlib.sha256(f"orom.hd.1/{actor}/{attempt}/{name}".encode()).digest()
        return int.from_bytes(h[:4], "little") / 2**32

    outline = OUTLINES[int(unit("outline") * len(OUTLINES))]
    result = {"head/head-" + outline: round(scale * (.12 + .21 * unit("strength")), 3)}
    for axis, extent, *pair in AXES:
        low, high = pair or ("decr", "incr")
        value = 2 * unit(axis) - 1
        if axis == "eyes/{}-eye-bag":
            value = .55 * value + {"child": -.1, "adolescent": .0, "adult": .20, "elder": .45}[row["age_band"]]
        for side in (("l", "r") if "{}" in axis else ("",)):
            # Keep both sides anatomically coherent while avoiding perfect mirror symmetry.
            side_scale = 1 + (.09 * (unit(axis + side) * 2 - 1) if side else 0)
            amount = round(abs(value) * extent * scale * side_scale, 3)
            if amount >= .005:
                result[axis.format(side) + "-" + (low if value < 0 else high)] = amount
    return result


def compile_rows(rows, stencil):
    manual = json.loads((HERE / "face01.json").read_text())
    signatures, trials, surfaces = {}, {}, []
    # Lock the manually authored pilot first, then the most constrained ranges.
    order = ("child", "adolescent", "adult", "elder")
    for row in sorted(rows, key=lambda r: (r["actor_id"] != "F01M01", order.index(r["age_band"]), r["actor_id"])):
        actor = row["actor_id"]
        require(actor not in trials, "duplicate actor ID")
        options = [manual] if actor == "F01M01" else (candidate(row, i) for i in range(MAX_ATTEMPTS))
        choices, chosen = [], None
        for i, option in enumerate(options):
            sig = signature(stencil.apply(option))
            # Keep a margin over the review threshold for later export rounding.
            score = min((distance(sig, prev) for prev in signatures.values()), default=1)
            if score >= REVIEW + .0005:
                choices.append((score, option, sig))
            if i < 5 and actor != "F01M01":
                continue
            for _, mix, sig in sorted(choices, key=lambda v: v[0], reverse=True):
                surface = stencil.surface(mix)
                if surface is not None:
                    chosen = mix, sig, surface
                    break
            choices.clear()
            if chosen is not None:
                break
        require(chosen is not None, f"{actor}: shape or deformation review required")
        trials[actor], signatures[actor], stats = chosen
        surfaces.append(stats)
    return trials, signatures, surfaces


def dry_run(rows, stencil):
    trials, signatures, surfaces = compile_rows(rows, stencil)
    require(digest(key(stencil.hashes)) == TARGET_SHA, "hm08 facial target inventory mismatch")
    report = {
        "scope": "Offline candidate shape stress test on one neutral template; not exported characters",
        "roster_sha256": ROSTER_SHA, "hm08_base_sha256": BASE_SHA,
        "target_count": len(stencil.hashes), "target_inventory_sha256": digest(key(stencil.hashes)),
        "authored_F01M01_controls": len(trials["F01M01"]), "trial_slots": len(trials),
        "households": len({x["household_id"] for x in rows}),
        "markers": len(IDS), "zones": list(ZONES), "max_trials_per_nonpilot": MAX_ATTEMPTS,
        "trial_coefficients_sha256": digest(key(trials)),
        "geometric_comparison": compare(signatures),
        "neutral_patch": {
            "triangles_per_trial": len(stencil.triangles),
            "tested_triangles": len(stencil.triangles) * len(surfaces),
            "min_normal_dot": round(min(v[0] for v in surfaces), 5),
            "min_area_ratio": round(min(v[1] for v in surfaces), 5),
            "max_area_ratio": round(max(v[2] for v in surfaces), 5),
            "max_displacement_obj_units": round(max(v[3] for v in surfaces), 6),
        },
        "exported_models_by_this_test": 0, "visual_acceptance": "unverified",
    }
    return trials, report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("data", type=Path, help="MakeHuman makehuman/data directory (hm08)")
    parser.add_argument("--roster", type=Path, default=HERE.parent / "roster/roster.json")
    parser.add_argument("--actor", help="emit one candidate target map instead of the test summary")
    args = parser.parse_args()
    rows = roster(args.roster)
    if args.actor and args.actor not in {r["actor_id"] for r in rows}:
        parser.error("unknown fictional actor slot")
    trials, report = dry_run(rows, Stencil(args.data))
    flagged = report["geometric_comparison"]["flags"]
    if args.actor and flagged:
        parser.error("shape similarity review required before coefficient export")
    print(json.dumps(trials[args.actor] if args.actor else report, indent=2))
    return int(bool(flagged))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, TypeError, KeyError, IndexError) as exc:
        sys.exit(f"Cannot compile shapes: {exc}")

