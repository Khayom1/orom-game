# LR-040 · Slope-relative wheel damping

## Official source and applicability record (accessed 2026-12-16 UTC before implementation)

- [BeamNG official Pressure Wheels](https://documentation.beamng.com/modding/vehicle/sections/wheels/): pressure wheels model real-time deforming tyres with nodes, beams and triangles. [BeamNG Beams](https://documentation.beamng.com/modding/vehicle/sections/beams/) describes compression/extension and beam damping. These are fidelity references, not a model or code donor; OROM retains four ray contacts, four springs and a rigid chassis. No BeamNG content or parameters are copied or licensed into this patch.
- [Godot 4.6 VehicleBody3D](https://docs.godotengine.org/en/4.6/classes/class_vehiclebody3d.html) cautions that its stock vehicle is unsuitable for advanced realistic handling; [RigidBody3D](https://docs.godotengine.org/en/4.6/classes/class_rigidbody3d.html) and [PhysicsDirectBodyState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html) support forces at positions and point velocity. OROM's existing custom Godot 4.6.3 integration stays. Documentation only, no source code copied.
- [Clint Whitlock, Force Controlled Semi-active Damping in Vehicle Suspension Systems, Texas A&M 1993–94, p. 5](https://oaktrust.library.tamu.edu/server/api/core/bitstreams/46f431d4-c697-4bf3-9903-f4c241d2a9bc/content#page=5) models relative velocity across the damper and a roadway elevation input. Direction and local derivative below are derived for OROM's ray model, not a reproduction of the report's unsprung-mass model, numerical data or figures. No external content imported.
- [US DOT/NHTSA heavy-vehicle ABS final rule](https://www.transportation.gov/regulations/federal-register-documents/03-20025) evaluates stopping and directional stability together in a curve. This motivates preserving control under braking/steering; no regulatory test, ABS or real vehicle performance is claimed.

## Design

For a stationary local plane with unit normal `n`, a suspension ray along
`-up` reaches ground at `anchor - up * distance`. Differentiating its contact
constraint gives `distance_rate = dot(point_velocity, n) / dot(up, n)`.
The input velocity comes from Godot's direct body-state query at the actual
contact offset. On flat ground with an upright chassis, the result equals
the previous `dot(point_velocity, up)`. On a rising ramp at forward speed,
negative distance rate adds a compressive damper force; on a falling ramp,
positive rate reduces force by extension. For oblique or nearly side-on
normals, denominator floor 0.5 prevents spikes and preserves sign. Continue
using the existing nonnegative load clamp, force point and tyre traction bound.
Moving-ground velocity and unsprung mass are outside this scope; this is not
a suspension solver, new ABS, soft-body deformation, or BeamNG equivalence.

Existing Sarband 4x4 and Dehqon pickup remain distinct: 2,600 kg vs 2,250 kg
empty plus up to 750 kg of secured cargo; distinct springs, wheelbase,
drivetrain and mass/inertia distribution. No new wheel rays or allocations
in the contact loop. No change to ownership, controls, offline play, LAN
snapshot/authority, model/asset licenses or fleet spawns.

## Native evidence · 2026-12-16 UTC

Base `d5629e836913caed12db935b06205746406b8134`. Actual production SUV/pickup
seats and drive input, GodotPhysics 3D, six headless 60-Hz runs before
and after the change (three vehicle/load cases × flat/rough). The stepped
road is fabricated test geometry: a 0.55 m rise over 2 m, a short crest,
and matching descent. Raw samples include all four wheel ray results,
compression, positions, velocity, chassis angle and braking
outcome. Pairs enter the fault surface within 0.004 m/s. No velocity or
pose override after spawning. The steering/braking maneuver is a native
guard, not a regulatory stopping-distance test.

| Chassis | Initial climb body rise, m/s | Peak front compression, m | Minimum ray contacts | Flat brake distance, m |
|---|---:|---:|---:|---:|
| Sarband 4x4 | 0.232 → 0.621 | 0.403 → 0.276 | 2 → 2 | 5.151 → 5.153 |
| Dehqon empty | 0.209 → 0.606 | 0.320 → 0.201 | 2 → 4 | 3.589 → 3.580 |
| Dehqon +750 kg | 0.162 → 0.350 | 0.243 → 0.162 | 4 → 4 | 2.323 → 2.329 |

Both native rough-lane verdicts remain **FAIL** (12/16 → 14/16).
The unchanged fixture still requires the SUV's peak front compression
below 0.22 m (actual 0.276 m). Its loaded-pickup approach speed criterion
also requires above 5 m/s; driver input and mass were preserved, and
both runs measured ~4.72 m/s despite completing the lane. These misses
are not marked as passing. The separate telemetry comparison checks
only matched-source observations; it reports both original verdicts
unmodified. Earlier body rise is not evidence of greater ride comfort:
minimum upright dot worsened slightly on all three vehicles, most for
the SUV (0.979 → 0.965); no vehicle flipped. Flat braking difference
was less than 0.009 m, but actual A35 timing, ride comfort, collision
deformation, full-world route regression and release acceptance are open.

```sh
godot --headless --fixed-fps 60 --path . --script res://qa/vehicle_rough_contact_test.gd
python3 tests/test_vehicle_rough_pair.py BEFORE.json AFTER.json
```

- Same raw fixture on both: `68dc1c072ca3ecf2d59eb491ca095651391ff06284fd6e4d0e42a6a8d206e518`.
- Baseline raw JSON SHA-256: `9b7c53b91d9197f808618f109c553a3fc8cf4dd0e043f6a7a2f9e38c77a38e3e`.
- Candidate raw JSON SHA-256: `b5b71d136bd8219fd41e1d3789fa307f1b10ead5429b11decda52d03f75dacbf`.
- Candidate SUV/pickup sources respectively:
  `0689885c9290e475380292a11374174b53d84b602533c2343cd8ed95cd1e15a9`,
  `df0b4266a5a127500b61b20ddeafe0e1f2f26e1f5f5590a17a3ef077c69f8caf`.

The analytic limiting cases do not require a runtime mode: for an
upright body, 6 m/s longitudinal travel over a 10% rise/fall gives
∓0.6 m/s extension rate; if the surface is side-on to the suspension
axis and denominator is zero, the helper uses 0.5 before
division. Actual rays reject wrong-facing / too oblique normals
before the solver reaches this helper. Broad near-vertical scene
acceptance is not claimed.

## Integration hold

This is a review Draft with the original rough-lane failures retained. It is
not ready to integrate. Diagnose the SUV crest response and separately
validate an appropriate loaded approach setup without weakening this fixture.
Owner inbox checkpoint `09a3b398f6cfbc5d92f868fe3ed8ddc17738a894` through LR-040. No owner file edits,
workflow changes, merge, paid service or new APK.
