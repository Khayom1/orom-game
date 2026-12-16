# J1 independent orchard integration review

**Static asset verification passed; production placement is blocked.** No
Godot import, renderer, native traversal, handset profiling, scene change or
release was made. This is J1 review at the PR boundary, not a change to the
J2 branch, scope, or status.

## Immutable inputs and provenance

- [J2 draft #49](https://github.com/Khayom1/orom-game/pull/49) head
  `a930c75f42c7c20c1b5058ff2200afbf2b640af3`, tree
  `9b4fe9799494cae940cbae2ab7cb2878d12a6b8c`, based on
  [J1 #30 `e9421b6f`](https://github.com/Khayom1/orom-game/commit/e9421b6f6cc0d0ed65f31fcba5396abb15728cd9).
  All 19 changed paths were additions in the allowed J2 asset/evidence scopes:
  ten GLBs, provenance and inventory, six asset proof/source files, and one
  reference note. No terrain, scene, default material, workflow or runtime edits.
- [Asset provenance at the exact head](https://github.com/Khayom1/orom-game/blob/a930c75f42c7c20c1b5058ff2200afbf2b640af3/assets/rural/reference_pack_lr053/PROVENANCE.md)
  applies the existing [rural artwork dedication](https://github.com/Khayom1/orom-game/blob/e9421b6f6cc0d0ed65f31fcba5396abb15728cd9/assets/rural/LICENSE.txt)
  and [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) to original geometry
  and colors only. The generator code and external references are not relicensed.
  The supplied generator uses authored numeric geometry and seeded variation;
  readback found no linked binaries, embedded or external textures/images,
  extensions, scans or materials with external resources in the ten GLBs.
- As separate corroboration, the exact generator geometry functions, with the
  file writer and command-line entry point excluded, regenerated all ten GLB
  hashes through an in-memory Python harness. This supports procedural
  provenance; it does not independently establish the history of artistic
  inspiration or broaden the external reference licenses.
- Each public GitHub blob was fetched at the exact head and its Git blob SHA-1
  and inventory SHA-256 matched. Apricot near: `d0f676a0942e9788040a605ae57a6170097ce4b88b520ca3f86c7ba8dac3e44b`;
  far: `19924e18f2468fde4ec8e0edf03f5c72cea550ed1542225a709c2211012d103b`. No J2 file was changed, copied into this review branch
  or republished.

## Independent binary readback and masks

All ten are single, identity-pose indexed meshes using metres, +Y and the same
opaque PBR values (roughness 0.94, metallic 0). Triangle indices are in range,
positions and unit normals finite, triangles nondegenerate with consistent
normal/winding, and actual bounds match the inventory. Same PBR values do not
guarantee one shared Godot Material resource or matching wind behavior.

| Pair | Near → far triangles | Decoded accessor bytes | Worst mask IoU | Largest AABB-edge change X/Y/Z (m) |
|---|---:|---:|---:|---:|
| apricot | 5,636 → 784 | 306,480 → 17,976 | 0.8667 | 0.1787 / 0.0076 / 0.1282 |
| blossom | 2,442 → 506 | 109,208 → 17,512 | 0.8512 | 0.0169 / 0.0681 / 0.0551 |
| crate | 784 → 108 | 35,448 → 6,696 | 0.9490 | 0.0000 / 0.0000 / 0.0030 |
| prunings | 972 → 288 | 35,064 → 13,152 | 0.9038 | 0.0008 / 0.0482 / 0.0027 |
| wall | 1,320 → 264 | 118,800 → 23,760 | 0.9373 | 0.0167 / 0.0014 / 0.0123 |

The committed GLBs total **695,568 B**; accessor arrays total **684,096 B**.
Apricot alone is 307,652 B near plus 19,132 B far (324,456 B of paired accessor
arrays). Near and far both occupy storage/import memory if loaded; only one
should draw for each tree. These are source-buffer figures, **not** Godot RAM,
VRAM, resident memory, frame time or draw-call measurements. Stable shared
materials/buffers and import allocations must be verified natively.

The independent 112×112 orthographic masks used a common fit and six azimuths
(0°, 30°, 60°, 90°, 120°, 150°; 12° pitch), without texture, wind, or depth
shading. Results are geometric comparisons, not a verdict on popping. The
apricot series is 0.8684, 0.8740, 0.8667, 0.8967, 0.8886, 0.8862.
The upper 13.33% projected discrepancy at the worst angle is a reason to
inspect the switch in motion, not to assume it is invisible.

## Hard blocker: low branches differ across LODs

Horizontal slices of actual triangles, maximum distance from the trunk axis:

| Height (m) | Near | Far |
|---:|---:|---:|
| 1.55 | 0.6823 m | 0.6823 m |
| 1.70 | 0.8142 m | 0.8142 m |
| 1.80 | **2.5602 m** | **0.9027 m** |
| 2.00 | 2.5244 m | 1.9373 m |

The old trunk body is a 0.26 m × 2.00 m × 0.26 m box. It does not cover those
branches, and the independent meshes move the low visible perimeter at the
switch. Reusing that box alone cannot prove believable head/camera clearance.
Do not enlarge the trunk collider across walking routes, prune the J2 assets,
or replace an existing production tree without a separate reviewed solution.
The files have no existing leaf shader wind channel or dedicated middle mesh,
whereas #30 uses three levels and original low-cost shadows. Neither wind nor
native material or visibility parity is accepted.

## Exterior-only J1 pilot outline, not executed

Use the existing edge slot row 0 / column 0: **(-425, 704) X/Z**, from #30's
orchard origin (-405, 720) plus (-20, -16). Sample Y from the actual
`Rural.height`, not a new grade. Keep authored metres (no double application of
the old tree scale) and leave the existing trunk/collision and all stock
gameplay paths untouched. In a disposable, explicitly opt-in QA scene, compare
one variant at a time from outside this specimen, not under the branches.
No default scene edit or final production placement is proposed.

On the exact six authored road polylines, the nearest road centerline is
15.5242 m away, 12.9242 m beyond the nominal 2.6 m road edge. The conservative
near/far union radial bound is 3.922 m, leaving 9.0022 m to that edge.
The candidate exterior observation sweep from **(-410, 700) to (-418, 701)**
stays 7.6158 m or more from the trunk axis, or 3.3838 m beyond the combined
candidate-canopy radius and conservative 0.31 m player radius. This is a
static XZ comparison against one specimen and the authored road polylines.
It does not prove terrain support, invisible footholds, neighboring trunks,
rock and decoration clearance, or arbitrary free-roam paths.

Gate order once a writable exact isolated checkout and the native slot exist:

1. Stage the exact reviewed two GLBs on the same base without touching J2's
   branch, load them, verify Godot mesh surfaces/material reuse, min/max and
   physical-ground match. Test the exterior corridor at each end/along the
   segment with a continuous capsule sweep, ground rays and real thumbstick
   movement. Stop if safe route or existing collision cannot be preserved.
2. Compare against the unmodified 30-tree orchard with its original wind,
   physics and shadow paths, then only in QA compare one isolated specimen.
   Inspect both native levels at one pose/unit scale. Require exactly one
   mesh submitted per sample, stable hysteresis across the stock 25 m
   near threshold and 190 m cutoff, both active world/phone cameras, no
   duplicate cast, no rapid reversals, and no hidden baseline alterations.
3. Capture native day/cloud/wind tests at both levels and the switch, including
   screen/head clearance from the validated exterior path; measure import and
   incremental working-set, triangles and draw calls; compare actual handset
   frame times before requesting any production placement. A production
   candidate must separately resolve the 1.55–1.80 m low-canopy behavior
   and stock wind, shadows and middle-LOD compatibility.

## Reproduce the independent check

On exact source inputs, with read-only access to the original GLBs and layout:

```sh
python3 -B tools/review_j2_orchard_pair.py assets/rural/reference_pack_lr053 \
  --layout-source game/rural_layout.gd
```

On the read-only cloud instance, the exact public GLBs were streamed into the
independent Python 3.12.16 checks in memory. Ten geometry readbacks, ten
rebuild comparisons, six-angle masks for each set, rejected truncated GLB,
wrong bounds and synthetic external-buffer metadata even with matching
fixture digest; a drifted layout source pin was also rejected. No output
assets, scenes, importer cache or user data were written; no Godot ran.
Inspector source SHA-256: `442977ed291e78b71848e80a095e0f5033e3ba13c326e6b37c02934925377399`.
See [glTF 2.0 mesh/accessor and binary rules](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html)
and [Godot visibility/LOD ranges](https://docs.godotengine.org/en/4.6/tutorials/3d/visibility_ranges.html);
these document the inputs/design, not verification of the game.
