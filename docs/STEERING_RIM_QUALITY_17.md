# Steering rim frame correction — isolated candidate

This candidate is based on `0eaa863ffe32060ca7be086efd648ed705b40bf6`.
It corrects a visible wheel-mesh defect found while reviewing the original
six-view cabin capture. It does not change steering physics, hand targets,
animation, seat or foot locations, the wheel pivot, or the camera.

## Observed defect and preserved evidence

The actual full-turn screenshot `cabin-quality-day-steering-turned.png` from
the 0eaa run shows a broken, folded wedge near the upper-right rim. The same
defect exists in the prior cabin image. The generic authored tube function
chooses its cross-section frame from either world Y or X according to a
tangent threshold. On the planar steering ring that choice flips the frame
between +Z and −Z. Joining successive sections by the same vertex number
therefore twists the strip at those boundaries.

The earlier actual triangle oracle also found that two of those twisted
triangles made nearest-face-plane solid classification unreliable. That
oracle was corrected separately to require agreement from three independent
deduplicated rays. Its rejected signed-distance results remain preserved;
they were not reclassified as passing original evidence.

On the old, unchanged rim, the 0eaa actual native test passed 120 checks and
the untouched six-view cabin observer passed 23. The retained wrist/seat
gate passed 90 on identical runtime code. Those counts belong to the old
rim and are **not imported-model or render results for this candidate**.
The actual images showed closer contact, but broad palms and partially
occluded fingers still require the separately prepared close-up observer.
The parked pickup image has no visible driver and is not pickup-grip proof.

The original raw evidence is in
`OROM-steering-grip-0eaa-native120-mobile23-evidence.zip`, SHA-256
`e90f0d3115b62aed8778087fe01ffc5f9c8fe3cd27044e13dd084df0c02b634c`.
Its separate model review explicitly leaves overall hand-art acceptance
false. All previous failure receipts and baseline images remain unchanged.

## Bounded construction

The SUV remains a 48-section ring with 10 points per cross-section, 0.19 m
centreline radius and 0.022 m tube radius. The pickup remains 40 × 8 with a
0.19 m centreline radius and 0.021 m tube radius. Both keep the exact
`(-0.49, 0.63, -0.48)` authored pivot and existing materials.

Each builder now has a dedicated `steering_ring` function. Its cross-section
axis is fixed at semantic −Z, and its other axis is the inward radial vector
of the XY ring. The normal is the corresponding analytic tube direction.
The generic `tube` functions and every other call are byte-identical to the
base after removing this dedicated function and restoring the one rim call.
No body seam, wheel spoke, airbag, trim or collision is changed.

Blender 4.3 documents
[`Mesh.normals_split_custom_set_from_vertices`](https://docs.blender.org/api/4.3/bpy.types.Mesh.html#bpy.types.Mesh.normals_split_custom_set_from_vertices)
for explicitly supplying the vertex normals. This prepares the authored
recipe for future regeneration. A Blender re-export was **not performed**
for the current candidate. The historical Blender 4.3.2 metadata is retained
as historical generation information, not a claim about a newly verified
local executable.

## Reversible GLB successor

`tools/steering_quality_rim_patch.py` requires the exact two 0eaa model hashes.
It maps the actual existing rim positions to the fixed planar ring, then
appends only the repaired rim indices and normal arrays. It redirects only
those two accessors in the existing steering primitive.

Every prior binary byte is retained. All position bytes and accessors are
unchanged, including the rim itself. All other primitives, node transforms,
materials, triangle counts and material-surface counts are unchanged. The
pickup shares its rim material primitive with its airbag; all 56 non-rim
vertices, their normal bytes and all 108 non-rim triangles remain unchanged.

The new `assets/vehicles/instruments/rim_patch.json` contains an exact
reversible record. The inverse reconstructs the whole pre-rim GLB, not an
approximation. The small adapter in `tools/cabin_quality_model_patch.py`
then runs its original dial-removal verifier on that reconstructed asset.
`assets/vehicles/instruments/model_patch.json` remains byte-for-byte intact,
SHA-256 `ff7a29b61ec66b4a966b883c5466fbafffd763530cf2c1fbfd8cda1cbd5190df`.

Both model manifests, the rural asset/source provenance and the instrument
source-hash manifest are refreshed. The instrument artwork and every audio
asset are unchanged. No new downloaded or paid material is introduced;
the original procedural geometry/material licence remains CC0-1.0.

## Completed source and decoded-geometry checks

The actual pure-Python derivation, all four asset/provenance validators and
18 focused tests passed. The tests cover exact intermediate and original
reconstruction; full prior binary and position preservation; two-accessor
scope; actual ring counts and closed outward manifold; pickup non-rim
preservation; dedicated-builder scope; and rejection of altered positions,
pivots, materials, non-rim normals/triangles, recipe hashes and prior JSON.
Updating only an outer hash does not allow those mutations to pass.

| Model | Rim vertices / triangles | Position change | Minimum outward face cosine | Candidate SHA-256 |
|---|---:|---:|---:|---|
| Sarband 4x4 | 480 / 960 | 0 bytes | 0.993725 | `f7d525306d492b1c8fb1d92a19ef58d99ef105fb51a5bc1930a5b7ffb6966773` |
| Rural pickup | 320 / 640 | 0 bytes | 0.989875 | `22b1ca22498f8b70ef4d785b5a011b7399f3d28399d65165ecf4ed64988cb88f` |

Matching the existing float32 positions to the analytic source construction
needed only 0.0604 μm / 0.0671 μm maximum rounding tolerance. This is a
measurement of the existing point set; the patch does not write rounded or
regenerated position values. The repaired triangle topology is closed and
consistently wound. A separate decoded centroid-normal comparison improves
the worst old rim-face cosine from 0.4467 to 0.9921 for the SUV and 0.5058 to
0.9865 for the pickup. These are geometry measurements, not visual ratings.

Commands, run from this checkout without a Godot process:

```sh
python3 tools/steering_quality_rim_patch.py
python3 tools/cabin_quality_model_patch.py
python3 tools/cabin_quality_assets.py --check
python3 tools/rural_vehicle_assets.py --check
python3 -m unittest discover -s tests -p test_steering_quality_rim_patch.py -v
```

## Required next acceptance

No Godot import, native scene, Blender process, MovieMaker or renderer has
run for this repaired asset yet. Those steps remain separately scheduled.
The imported models must pass the unchanged actual skin/rim and steering
tests, then the original cabin views and the additive full-body/close-up
observer must be inspected. The old GPU import cache must not be reused as
if it represented these new GLBs. The repair changes no renderer budget or
draw-call count by design, but no performance saving or physical-device
result is claimed.
