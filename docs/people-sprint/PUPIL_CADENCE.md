# Match pupil stride cadence with native movement

The old walking clip chose its speed once, just as the pupil accelerated. All three existing pupil rigs got stuck at 0.55× despite settling near 1.12–1.20 m/s. This caused large forward movement in low ankle parts of the real animation while the capsule was properly grounded.

Change only the existing three pupils' body rigs. Scale each rig's measured linear reference by its displayed size and let physical movement, not initial input velocity, set cadence. The walking direction, physics, school schedules, pathways, animation geometry, adult cadence, UI and export list stay unchanged. This is one arithmetic change during already existing animation updates, not foot inverse kinematics or a new asset.

## Native flat-track reference (7-, 10-, 14-year-old examples)

| Rig | Median low-ankle horizontal travel before | After | After p90 |
| --- | ---: | ---: | ---: |
| F01M04 | 0.6581 m | 0.0695 m | 0.0973 m |
| F01M03 | 0.5518 m | 0.0329 m | 0.0387 m |
| F02M04 | 0.3252 m | 0.0660 m | 0.0682 m |

All 295/295 sampled physics positions were on the floor for each model in both tests. The movement diagnostic tracks horizontal travel while ankles are in a contiguous low portion of their actual animation (per-clip 20th percentile height + 8 mm); this is a proxy, not foot vertex/sole clearance. It does not establish slope performance, shoe contact on irregular ground, natural turn or walk-stop blending, original San Andreas parity, or Android FPS. Edited reference footage can't supply a statistically equivalent bench: compare recorded stock walk/stops with the original-looking half of the [official Rockstar comparison](https://www.rockstargames.com/videos/rr54344t) in a separate visual review.

To repeat use the stock Godot 4.6.3 compiled pack and external `qa/district_people/pupil_stride_review.gd`. The fixture instantiates the exact shipped rigs and actors, drives a straight level 40 m segment, and measures near skeleton joints under native collision. Pass `-- --cadence-gate` to require 3/3 with median ≤8 cm and p90 ≤10.5 cm. No actual person measurements or facilities are implied.

## Diagnostic native regression witnesses

QA replay based on compiled 37d with only the one actor script changed (diagnostic, not a public signed APK):
- Near-rig cadence gate: **3/3** on the calibrated ages.
- Native stock occupancy: **78/78**; younger 11, older 10 and two existing teachers.
- Native physical passage: **6/6**; 21 distinct pupil identities each way, 21 cleared first curb, 137,769 grounded samples, at most seven physical pedestrians.
- Lightweight rig lifecycle: six identities, 72 genuine changes, no script/renderer warnings in these runs.

Diagnostic replay SHA256: `0f2bf63aea1f720bcb02958afb8e5e4c9dcab4b5de75f192c7b1b22e9d6d66db`.
