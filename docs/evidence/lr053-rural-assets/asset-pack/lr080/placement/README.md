# LR-080 · Orchard lane and irrigation edge placement handoff

**Asset evidence only.** No game project, placement, collisions, terrain,
player sizing, controls, or release files changed. This package turns
the #88 gallery's static drawing assumptions into a reproducible,
machine-readable placement handoff for the integration owner.

## Decisions before placing

* Keep the **low, wide original apricot** (`apricot`) distinct from
  `training_apricot` and the four seasonal variants. At X = −4.00 m and
  the gallery yaw, the tree's worst near/far extra margin outside the
  2 m central strip is **0.180726 m** at datum. Arbitrary yaw reduces
  that to **0.090269 m**: the strip is still clear, but falls short of
  this packet's **illustrative** 0.10 m buffer. Across the investigated
  −0.25 m to +0.50 m grade range, require at least **4.023764 m**
  pivot-to-center setback for the same illustrative buffer at any yaw
  (round up, e.g. to 4.025 m, and allow additional integration tolerance).
  The previous X = −2.68 m breaches the strip by **1.139274 m** and
  crosses the center by **0.139274 m** at the shown yaw.
* On the irrigation edge, use **`lr061/riverside/willow`**, not
  **`lr061/orchard/bank_willow`**. The smaller willow at −3 m from
  center has **0.366057 m** of margin at the shown yaw and **0.294552 m**
  at any yaw outside the 1 m strip. The larger variant at that same
  position intrudes **1.562718 m** into the strip at the shown yaw.
  These are different mesh IDs, not alternative names for the same asset.
* For the trained apricot or any one of the four seasonal meshes
  at grade 0, the maximum radial reach in the 2.15 m band is
  **0.119000 m** across both LODs. Do **not** reuse that number after
  raising the path. In the band **0.50–2.65 m** over the pivot,
  the trained far mesh reaches **0.538831 m** and seasonal near meshes
  can reach **0.442137 m**. The tree at X = +4 m still clears the
  central strip: the negative control rejects the assumption of a
  stem-only envelope, not the original far-setback placement.

The [report](placement_report.json) preserves measurements by exact
variant, tier, yaw and grade, including the continuous grade union.
A positive margin means the rendered mesh in that band stays outside
the reference strip; a negative margin indicates intrusion in the strip
projection. The 2.15 m height, 0.10 m buffer and 0.15 m stem-envelope
diagnostic are **reference parameters**, not safety or gameplay
specifications. Source inventory proxy hints appear separately and are
never used as canopy dimensions or treated as actual colliders.

## Geometry and reproducibility

The checker reads indexed float positions from byte-pinned GLBs with one
static identity node. It clips to the specified Y band using triangle
edge intersections, not extrema of only the original in-band vertices.
The shown-yaw result projects onto X across the strip. The arbitrary-yaw
result uses the maximum horizontal radius of the clipped geometry,
preserving the worst tier or seasonal variant. At a constant-height band
above a path grade `g`, it measures `[g, g+2.15]` relative to the mesh's
pivot. For all constant grades in `[gmin,gmax]`, it measures the full
union `[gmin,gmax+2.15]`; unlike discrete sampling, this cannot miss
an extremum at an intermediate grade.

Assumptions: +Y up, unit scale, level physical reference planes at
each grade, yaw only, a straight strip along Z, and the same unchanged
source bytes. The strip is treated as infinite along Z for the X
projection; actual finite edges or curved lanes need localized geometry
checks. No wind, bent trees, terrain relief within a strip, active
rigs, collision proxies, player capsule, or engine/device verification.
Recompute for different imported versions, grades, rotations, scales
or transforms, then test traversal and LOD switches in-game before
acceptance.

The verified inputs are [#64](https://github.com/Khayom1/orom-game/pull/64)
`bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c`,
[#80](https://github.com/Khayom1/orom-game/pull/80)
`0a66d68c8b4996fe18590a38d97293a530b661fa`, and
[#88](https://github.com/Khayom1/orom-game/pull/88)
`6763d9cedcb2e59e0f1bc4f077802973e6bb9e75`. All **24 file hashes** are
listed in [placement_inputs.json](placement_inputs.json); four paths
are #88 evidence. No models or comparator files are duplicated here.
The checker verifies the exact gallery's recorded instances and original
zero-grade slab values before emitting the expanded grade evidence.
Python 3 with the standard library is sufficient. From a checkout of
OROM with the three commit objects available, run:

```sh
set -eu
repo=$(git rev-parse --show-toplevel)
packet="$repo/docs/evidence/lr053-rural-assets/asset-pack/lr080/placement"
tmp=$(mktemp -d)
mkdir "$tmp/base" "$tmp/seasonal" "$tmp/gallery"
git archive bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c \
  assets/rural/reference_pack_lr053 | tar -x -C "$tmp/base"
git archive 0a66d68c8b4996fe18590a38d97293a530b661fa \
  assets/rural/reference_pack_lr053/lr072 | tar -x -C "$tmp/seasonal"
git archive 6763d9cedcb2e59e0f1bc4f077802973e6bb9e75 \
  docs/evidence/lr053-rural-assets/asset-pack/lr075 | tar -x -C "$tmp/gallery"
python3 -B "$packet/test_clearance.py" -v
python3 -B "$packet/check_clearance.py" \
  --base "$tmp/base" --seasonal "$tmp/seasonal" --gallery "$tmp/gallery"
```

A replay compares the complete report byte-for-byte without modifying
it. To inspect fresh output, add `--write "$tmp/replay.json"`; an
existing output path is refused. The six tests reject a malformed GLB,
a mutated or missing source, a touching strip, and a pivot inside the
strip, verify yaw on both sides, prove a straddling triangle survives
band clipping even if no original vertex is inside, and pin the
measured positive and failing controls. No source validator is
executed from a frozen commit; evidence files are only read as data.
