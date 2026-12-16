# LR-127 visual geometry revision 2: actual wheel clearances

This additive original-art revision addresses the eight isolated test vehicles.
Frozen original meshes and generator v1 remain immutable. The runtime chassis
and physics are unmodified. Raise the painted wheel openings and trim shape to a
continuous, conservatively projected tire envelope through recorded bump,
steering and roll. Use inboard wheel tubs cut into cabin **geometry**, not
hidden tires, upward wheels, clipping masks, or false colliders. Keep the
illustrative seat/steering markers and trim/profile identities. The W220 crown
has a continuous fender belt instead of a rib crossing underneath the arch.

Use the exact pinned chassis catalog for every art wheel socket and swept
profile. VAZ-2110 rest tracks now match physical 1.410/1.380 m (5 mm outward
per hub relative to art v1); W220 axle-mount wheelbase now matches the exact
stage's 2.965 m (2.5 mm per hub). Those are exact stage values, not a revised
OEM certification. The other six unchanged art plan positions also reconcile
to zero residual at test resolution. Full-size near and far tread meshes stay
at their stable solver centers. The integration reader's loaded radial Y/Z
scale is still distinct from the showroom's unloaded radius.

## Rebuild and test

From the directory holding the frozen sibling art and chassis paths:
```sh
python -B build_revision.py --art-v1 ../art \
  --chassis ../chassis/chassis_catalog.gd --output /your/scratch/fresh-v2-generated

python -B replay.py --engine /path/to/Godot_v4.6.3-stable_linux.x86_64 \
  --art-v1 ../art --chassis-catalog ../chassis/chassis_catalog.gd \
  --chassis-runtime ../chassis/road_chassis_3d.gd \
  --stage-visual /path/to/exact/stage_visual.gd --work /your/scratch/fresh-v2-test
```
Both outputs must be absent and their parents present. The whole generator,
base art manifest and chassis catalog are SHA-pinned; no images or third-party
meshes are read. Rebuild in ordinary Python and optimized mode produced
identical bytes for all 40 glTF and manifest; generated meshes and Godot
import caches are deliberately not included.

The exact Godot 4.6.3 headless replay used actual imported indexed wheel
triangles and six signed triangle-edge tests after AABB prefilter, counting a
crossing only for actual mesh triangles. All 2,880 wheel positions passed:
both LOD tiers, all eight four-wheel models, ± half/max exact front
Ackermann inside angle (39.8–45°) and zero, full droop, rest, 35 mm, 80 mm,
and each axle's full bump travels (88–156 mm), and three rotational phases.
It checked exterior paint, trim, glass and the near interior. The unmodified
142-control showroom replay still passes original paint, cabin, near/far,
hub, proxy isolation and geometry budgets. See the locked receipt for exact
rates, per-model counts, source SHA-256 values and numerical residuals.

This is discrete mesh evidence and a conservative opening bound in vehicle-
local coordinates, not a world-slope/obstacle or body-collision test. Flat
tread rest at zero phase is exact. Polygonal near/far tires still vary in
visible support height with rotation (per-model µm values in the receipt);
the tread facets are not a real contact solver. None of this grants world
mount, key/ownership, actual rider fit, interior/door/egress clearance,
free-moving AI, native framebuffer, FPS or device acceptance.
