# LR-130 original detached locomotion on the Fleet adult rig

This is a runnable, original animation deliverable, not an installed character or a replacement face/body/wardrobe. `lr130_detached_motion.glb` contains eight 90 Hz sampled clips on an exact local copy of the Fleet named skeleton. The embedded visible geometry is skinned **skeleton preview lines**, not the Fleet villager mesh. `create_motion.py` regenerates the GLB and the two JSON contracts with Python and no engine or external library.

| Clips | Supported role |
|---|---|
| `idle` | Looped relaxed rest/breathing/head pose, both feet down. Neutral frame matches the original bind pose. |
| `start_left`, `start_right` | From the neutral idle frame, one foot stays planted while the other steps into the appropriate half phase of the walk loop. |
| `walk` | In-place keyed loop at 1 s and 62% nominal stance. It expects a separate matching, straight, level 0.92 m/s reference path. |
| `stop_left`, `stop_right` | Symmetric anchored stops, entered only at walk phase 0 or 0.5. Off-phase stop should wait for the stated phase; arbitrary interruption/blending is not established. |
| `look_left_hold`, `look_right_hold` | Stationary upper-body look/return, with feet and heading unchanged. Not a turning, pivot or steering animation. |

The exported node indices, exact parent/basis/rest values, order of all 21 skin joints and all 1,344 inverse-bind bytes match the exact Fleet base GLB; the base 3D mesh still has no animation embedded and was not modified or evaluated in motion here. The unaltered independent 8 slots remain driven by their named parents. All original motion samples hold `Character` and `Rig` fixed; every articulation keeps its rest segment translations. The only authored position track is a centered Hips-Y pose correction, at most 65 mm below neutral. No embedded build, stock or native app is modified.

Independent GLB decode + quaternion interpolation/FK sampled at four subdivisions of each key interval, including a second walk cycle. On this one analytic flat route, 4,886 planted sole samples show a maximum 0.119 mm target deviation; no claim that the real game's feet are always planted. Holding the external path fixed instead gives about 570 mm stance drift; running it 10% slow gives about 57 mm. A real controller, acceleration, terrain slope, sole alignment, installed mesh skin, clothing, look-grounded turning and device performance are unverified.

The original data-only capsule is separate: radius 0.22 m, total height 1.66 m, center y=0.86 m, bottom y=0.03 m. Nominal art sole y=0.009 m leaves a 21 mm gap to that proxy bottom, so no floor-fit/physics-registration claim. The capsule is not a triangle mesh, anatomy/crowd clearance claim, or gameplay authorization.

```sh
set -euo pipefail
sha256sum -c SHA256SUMS
for mode in -IB -IOB; do
  python3 "$mode" check_motion.py --bundle . | cmp - analytic-replay.json
  python3 "$mode" check_fleet_asset.py --bundle . \
    --fleet ../orom-lr130-shared-character-rig/asset/original_adult_neutral_a.glb | cmp - fleet-rig-match.json
done
```
