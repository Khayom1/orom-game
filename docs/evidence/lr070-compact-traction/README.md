# LR-070 · Compact front-axle demand transfer

**Scope / evidence status:** Draft against [#38 at `f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`](https://github.com/Khayom1/orom-game/pull/38). Two existing front-drive classes only: sedan **Сафо** and hatchback **Лола**. Formula and source checks verified below; **engine and real driving gate not run**. No merge or live-game acceptance. No other chassis, placements, player controls, networking, persistence, costs or release behavior changes.

## Defect in the stock force equation

Two front wheels receive half of the requested drive each, then each value is independently capped by its local contact force circle. If one actual patch saturates while the other still has room, the existing controller discards all excess request without considering the second patch. This is a matched numerical demonstration of the equation, not a pre-change recording of a vehicle stuck on a road. The local OROM road classifier exposes gravel and ordinary ground, not a distinct paved track in this fixture.

## Implemented behavior

- With occupied authoritative forward drive only, sample the actual front-wheel contact data already produced by the existing four rays. Adjust only in a dry, effectively straight 0–4.2 m/s window, with no brake input, controlled yaw, and two supported front tires on a gravel/gravel or gravel/ground pair. Untagged, water, wood, sand, unsupported, wet, reverse, opposite-pedal and ordinary dry ground cases retain the stock force distribution. No curve assumes a particular real differential.
- Compute longitudinal room while preserving that wheel's lateral request under the same traction circle. Move only recoverable request from a saturated tire to the supported opposite tire, which must have positive spare. Keep the combined requested front-axle thrust fixed; apply both forces through the same original combined-grip limit. Rear wheels get no drive as before. No new ray, wheel, torque actuator, force limit, sensor, direct velocity write or added input.
- Bound the change to 6.5% of combined demand and 560 N/s towards a new bias; it fades near the speed/steering/yaw limits. Losing headroom immediately reduces output and choosing the opposite side first zeros it. Brakes, existing spring rates/load calculations, anti-roll, drag, speeds, mass, seat/cargo contracts, vehicle identity, LAN and saved records are not changed. Four small buffers are initialized once per compact; no new per-physics-step buffer allocations. This is bounded demand splitting, **not** physical differential/gearbox/brake-based TCS hardware or a claim of parity with another game. Yaw/pitch on actual bodies remains an explicit acceptance gate.

## Primary references (behavior inspiration only)

- [BeamNG Pressure Wheels](https://documentation.beamng.com/modding/vehicle/sections/wheels/) distinguishes ground friction, speed, and tire load; [BeamNG Rotators](https://documentation.beamng.com/modding/vehicle/sections/rotators/) connects torque coupling to the differential/outputs. No BeamNG constants, source code, assets or simulation technique imported.
- [Fiat Panda Cross, manufacturer overview](https://www.media.stellantis.com/em-en/fiat/press/fiat-panda-cross-the-first-of-its-kind) documents an actually brake-based wheel-slip system in an AWD design; the compact change does **not** introduce that hardware or AWD. [Toyota Hilux, manufacturer engineering release](https://media.toyota.co.uk/new-hilux-improves-off-road-control-and-on-road-poise-with-dynamic-upgrades/) distinguishes low-grip acceleration aid from low-range active traction control. Our existing loaded pickup is not modified by this draft.
- [Godot 4.6 PhysicsDirectBodyState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html#class-physicsdirectbodystate3d-method-apply-force) documents applying position-dependent force each physics update. The code keeps the existing custom rigid-body solver, rather than introducing VehicleBody3D or changing integration.

## Static numerical evidence

An independent JavaScript translator exercises the exact authored scalar helper expressions (not the Godot parser or chassis). Seed `20261216`; **25,000** deterministic parameter cases and **129,271** assertions across symmetry, sum, spare/deficit bounds, slew, abrupt side changes and special modes. **4,212** sampled states produced a nonzero transfer; maximum combined demand error was **0 N** in that arithmetic. Finite/NaN, excluded surfaces, braking/wetness, and left/right ramp checks also passed.

One 3,300 N sample (illustrative inputs, not measured tires): front acceptance 1,200 N left / 2,350 N right. Stock requests 1,650 / 1,650 N. First frame request bias is −9.333 N; settled requests 1,435.5 / 1,864.5 N, preserving 3,300 N total. This allows **214.5 N** more on the supported side in the one-dimensional example, without increasing the saturated side's draw. Headroom reversed → **0 N** first. Do not convert that sample into a claimed launch-time or hill-climb improvement.

## Native continuation gate

Use verified Godot 4.6.3-stable Linux with a disposable local checkout, no export, network, release or saved world.

```sh
godot --headless --audio-driver Dummy --path . --fixed-fps 30 -s qa/lr070_compact_traction_split_test.gd -- --unit-only
godot --headless --audio-driver Dummy --path . --fixed-fps 30 -s qa/lr070_compact_traction_split_test.gd
```

For an exact stock run, stage the fixture and the pure new helper beside immutable #38 **without** replacing `game/rural_compact.gd`, and add `-- --exact-base` to the second command. The footer `LR070_COMPACT_SPLIT` emits both normal-motion measures and failures. Candidate additionally compares actual cars to the same implementation with zero demand transfer forced only by an isolated QA subclass. Production uses no toggle. All samples run the ordinary board/loan and drive input with symmetric synthetic support plates placed at a real gravel-to-ground classifier edge; no player or chassis is teleported during measurement. The cross-plate support difference is authored fixture geometry, not a claim of actual geographic terrain. Require a successful four-contact A/B gain in **each** class, held brake/reverse/wet and level-ground controls, prior yaw/pitch/step tolerances, and the existing compact/loaded-pickup/fleet fixture regressions before general acceptance. Use a real Main gravel route as a subsequent integration check; no full fleet or Android performance claim.
