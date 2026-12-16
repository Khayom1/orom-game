# J2-113-C / LR-116 · beach SUV traction, service braking and parked drift

**Source and inert controls only. No engine, driving, stock edits, profile access, capture, build or publication.** All three driving cases remain **HOLD**. This is a detached QA proposal for the original `beach` SUV at [#90 b4b69a39](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1), not a claim that an observed car handles well. The sole prospective additive script is [the reader](additive/qa/lr116/traction_observer.gd); the other files are offline tools and evidence. No road, fleet registration, body, model, scene, settings, project, autoload or save changes. The parser never opens Godot.

## What the exact source establishes

- [Stock vehicle.gd:406–488](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/vehicle.gd#L406-L488) writes the accepted hit position to `_tyre_contact_previous[i]` **before** the fast-return path. A miss clears it to INF, but can leave the last material label. Each corner therefore needs the actual bool hit, finite stored point, original material, finite spin and unambiguous positive compression. No new ray is substituted. Mask 1|16 and the coordinate-based surface classifier do **not** establish which collider, shape, road or terrain supported a wheel. Identity, ownership and actual support remain separate holds.
- With the stock .44 m radius and .54 m spring rest, unclamped depth is `.98 − compression`. The four body-local positions are the pinned anchors translated up by `compression − .98`. The reducer checks all six pair distances, fits an orientation-preserving rigid frame from three noncollinear corners, then checks the fourth corner and compares the fitted pose with the exposed body. It catches mixed or stale corners, a coherent translated rectangle and reversed index order. This is geometric consistency, not a unique integration timestamp. Even a genuine point does not reveal a normal, contact force or a wheel RID.
- A positive spring reading alone is insufficient: **.02 m × 45,000 N/m − .25 m/s × 4,400 N·s/m = −200 N**, clamped to zero. The script has no load cell. Stock wheel spin is the integral of longitudinal patch velocity divided by radius with a minus sign, not independently simulated tread speed. The reported spin-derived distance and chassis lateral projection are proxies, never an independent tyre slip ratio.
- [ProductWorld](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/product_world.gd#L325-L361) samples [controls](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/touch_controls.gd#L216-L224); the reader distinguishes W/touch accelerate, Space/touch brake, coasting, forced exit brake, and unattended engine-off parking. Current command and latest exposed physics state may be out of phase. A matching control value is not proof of genuine human input.
- The scan rehashes 86 Git blobs, including all 82 GDScript files under stock `game/`. The only direct `.set_weather(...)` call found is [Settlement:176](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/settlement.gd#L176) for its registered cars. Main's two original family placements are **not** the beach SUV. Merely retaining a climate handle is not a weather write. No direct external wetness assignment was found. Do not label beach physics as wet on the basis of weather art. A nonzero vehicle wetness or rainfall field stops this exact-stock trace for review. No pickup aggregation: its radius, spring tuning, damper and brake constants differ.

## Model versus measurement

[The replay](source-replay.json) includes the stock arithmetic and the full control list. The arithmetic walker reads the exact original right-hand sides through an allowlisted expression reducer. It does not run project code. Under illustrative level equal loading (2,600 kg, assumed 9.81 m/s², 6,376.5 N per patch, no shear/axle transfer, aligned normal), these are **single-patch model values**, not measured forces or stopping distances:

| Surface | Dry μ | Model μ at wetness 1 | Rolling cap, N | Dry traction circle, N |
|:--|--:|--:|--:|--:|
| Gravel | .83 | .6391 | 120 | 5,292.495 |
| Ground | .78 | .6006 | 170 | 4,973.670 |
| Sand | .65 | .5005 | 250 | 4,144.725 |

In this specific model the 2,450 N launch demand fits all three dry circles. A 6 m/s service-brake request instead reaches the circle, and side demand reduces available longitudinal braking. A hypothetical aligned 10° grade contributes 1,107.268 N downhill per patch; the static term cancels it with a brake under these assumptions. No weather injection, tyre retuning, friction change, rolling experiment or equilibrium claim follows.

## Future observation contract, currently non-runnable

[Admission is blank](fixture-handoff.NON_RUNNABLE.json). The public method always holds. The private reader and context also refuse a blank receipt before reading the scene. There is no launcher, registration, authority issuer, input synthesis, capture sink, checkpoint reader, world mutation or file I/O in the proposed script. A separate approval, author-reviewed implementation and independent custody check must precede any real use. Changing a digest string is not an admission system.

A future authorized observer would need separately authenticated normal entry and ordinary driving from a fresh isolated profile on the exact stock scene. The detached seam only covers a local seated driver through exit and parking, not how that seat was obtained. It retains one context across consecutive 60 Hz physics observations after ProductWorld. It reports inputs, motion, stop response, forward-speed discrepancies, lateral proxy, path, net and maximum drift separately for **each** coherent four-corner surface. No interpolation or best-window search. It declines pause/focus/phone/UI, network, wrong vehicle/role, non-stock QA input mode, frozen/asleep/stream-blocked bodies, contact misses, stock clamp ambiguity, mixed surfaces, clock/continuity or impossible telemetry. No raw identifiers leave the in-memory reduction.

Use [reduce_case](tooling/traction_receipt.py) only on authorized in-memory records. Provide one bounded uninterrupted forward power → coast → service brake → optional release → exit transition → parking case per surface. Driving control windows need at least two timestamps; exclude overlapping or reverse pedals. No game commands are issued. Demand 65–67 transition observations around stock's 1.10 s exit, followed by exactly 721 parked timestamps: 120 settling intervals and 600 measured intervals. The first stop crossing is measured from the first brake command, not from an assumed integrator tick. Negative responses and return-to-origin excursions remain visible. A refusal means the data cannot support the requested comparison, not that the car failed. Keep the rejected case and reason in authorized custody; never substitute another surface or remove guardrails.

Only the historical [staged world QA](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/qa/vehicle_parking_world_test.gd#L62-L94) provides the comparison values: speed under .08 m/s after braking, then parked net drift under .015 m and peak speed under .01 m/s over 10 simulated seconds. It staged the player and synthesized inputs. Its four-contact fraction was >.99; this proposal more conservatively requires all four on every retained row. These are not new owner targets or observed results. The offline reducer is never an authentication authority and always reports a HOLD.

Other screening choices are QA data guards only: 120 simulated seconds per candidate, ±8192 m per coordinate, 16 binary32 ulps at the largest coordinate with a 0.1 mm minimum, four times that allowance for pose-fit noise, a one-tick pose-phase allowance using exposed linear/angular velocity and a .12 m centre-of-mass envelope, plus a 1 cm inter-frame jump margin. They can reject real motion. Native phase alignment, actual surface attribution, support ownership, non-teleport evidence, non-bypass input provenance and real-device behavior remain unproved.

## Reproduce source checks only

Use a trusted read-only local exact Git object database and an existing gdtoolkit 4.5.0 / Lark 1.2.2 installation directory. No fetch, filesystem writes or engine are needed. The parser reads the pinned grammar directly without a disk cache. Inert parser-tree tests substitute values only in the offline walker, not the candidate or stock. Synthetic wire inputs are fabricated for rejection testing only. The 162 float32 pose-grid cases are reported separately from the named controls.

```sh
python3 -IB tooling/replay.py --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT_DIR" | cmp - source-replay.json
python3 -IOB tooling/replay.py --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT_DIR" | cmp - source-replay.json
```

Syntax parsing and inert branches are not Godot typechecking, runtime, motion, sound, media, device or release evidence. The manifest binds this source packet only.
