# Steering palm contact — isolated candidate

**Status: prepared source and six static guards pass. No Godot parse, native
contact pass, cabin render acceptance or performance result is claimed for this
candidate.** Its unchanged base is
[`62e8fbbfa8cc9424f8f05d0b39af3e91f89c31b2`](https://github.com/Khayom1/orom-game/commit/62e8fbbfa8cc9424f8f05d0b39af3e91f89c31b2).
The four earlier posture changes came from `7957a25687de14c0765fb6d49631a640837b9dcb`.
They support real shoulder reach while keeping the seat, feet and limb lengths;
they do not establish palm or finger contact.

## Actual defect and evidence

The original `cabin-quality-day-idle.png` shows the left fingers inside the wheel
opening. The actual turned-wheel image shows the upper hand above the rim.
Both were directly opened. The separate additive observer subsequently captured
48 passing functional/frame/source assertions and seven original stills with
actual hand/finger matrices. Its report SHA256 is
`8941250d24d68c5fcd1e2a4bc8948db32b252317fd90ecbb92355cc058787520`.
The observer's rejected outer cadence check and later source-based audit remain
separate; none of those counters implies skin-contact acceptance.

The existing local-player, replica and rural-driver calls supplied two wrist
positions but no hand bases. The visual API already supported full bases; without
them, the hand kept orientation from the authored seated clip and arm solve.
Moving a wrist around the wheel therefore did not turn its palm with the wheel.

The old wrist anchors had radius 0.1767 m and depth +0.015 m. The actual unchanged
`Steering`/`Dark leather` mesh has a 0.19 m centreline radius and 0.022 m tube;
the wrist anchors lie within that tube. Actual original Rocketbox bind/weight
measurements place the palmar surface 0.020–0.074 m forward and 0.022–0.030 m
along its normal from the wrist. A wrist at the rim cannot stand in for that
surface. Source16 player GLB SHA256 is
`9164a3a41b60a4abbf3f8777f07b953f721d250a26ff1de95cba00f5b4b8cb76`.

A read-only reconstruction from the additive observer's native matrices and
original skin weights finds centimetre-scale digit gaps and penetration against
an analytic approximation to the actual rim. This diagnostic is not the final
mesh oracle. The new native test uses the original imported triangles directly.

## Bounded driving-only correction

Four runtime files change in the isolated branch:

| File | Change |
|---|---|
| `game/vehicle.gd` | Exposes the existing rotating wheel frame; wrist offsets account for the palm; explicit bases travel with the same frame. |
| `game/character_visual.gd` | Accepts that optional frame and uses the existing length-preserving digit solver only for explicit steering grips. |
| `game/product_world.gd` | Local and replicated drivers pass the real frame and bases. |
| `game/rural_driver.gd` | The actual rural driver passes the same contract. |

The imported wheel, controls, column, instruments, seats, feet, body mesh,
collisions and steering physics are unchanged. The calibrated candidate wrist
radius/depth are 0.14/0.07 m. Both original hand rigs use +X toward the fingers
and +Y toward the palm; the candidate points the fingers forward and the palm
radially toward the rim. Four distal pads wrap the far side, while the thumb
opposes on the near/inner side. The existing two-bone digit solve retains the
imported phalanx lengths. This is original procedural pose work, not new mocap.

Phone, stone, water, swimming, fishing, carrying and generic two-hand functions
are unchanged. Fishing/carrying retain their explicit non-steering opt-out.
The new frame parameter is optional and leaves the earlier API valid. Frame
queries use the same steering angle/pivot as the existing visual animation;
they do not move the wheel to meet the hands.

A small offline candidate evaluation with the actual player, visitor and Firuz
skin weights estimates palmar minimum gaps of 0.24–0.29 mm, all five digits
within 1.27 mm and no analytic torus penetration. Those values are **model
estimates**, not native or visual results. They selected a plausible candidate;
they are not substituted for the gates below.

## Required independent validation

The existing 90-assertion `qa/steering_quality_contacts.gd` is unchanged
(SHA256 `f7d9eb5aac0bd5b24e46ed52332a588342fc17ee8008ceb620161d6cbde37885`).
Its seat/feet/limb/contact checks remain required. The original 23-assertion
`qa/cabin_quality_capture.gd` is also unchanged
(SHA256 `d4aec85d1fe2deb8cff8e81c6f702fd6f35467d0094e060cf933725897aec359`).
All original cabin geometry and hand surfaces must remain visible.

New native gate: `qa/steering_grip_quality_test.gd`, marker
`OROM_STEERING_GRIP_QUALITY_OK`, report `build/steering-grip-quality.json`.
It reads the actual leather rim surface triangles and evaluates the original
weighted hand vertices. It checks all five digits separately, real palmar-side
vertices/normals, opposing near/far contacts, penetration and phalanx lengths.
It does not derive expected skin clearance from the runtime target constants.
Three actual imported models, both hands and multiple wheel angles are covered.

The fixed requirements are:

- No selected skin vertex more than 2 mm inside the imported rim.
- At least three palmar vertices within 6 mm, with minimum gap below 4 mm.
- Palmar surface normal opposes the contacted rim face (dot greater than 0.5).
- All five digits have actual surface distance below 8 mm, with the thumb on
  the near side and four fingers on the far side.
- Phalanx-length error below 0.1 mm, existing wrist error below 35 mm, and full
  solver release after leaving the driving pose.

`-- --before` observes the original three-argument production path when the new
frame API is absent, keeps failing contact assertions, and writes a distinct
`steering-grip-quality-before.json`. No failing baseline is renamed as success.
The complete before/after source inventories and actual engine/backend hashes
must accompany a run. Both required native gates use a 120-second outer bound
and fixed60; no timing benefit follows from those synthetic pose advances.

```sh
godot --headless --audio-driver Dummy --fixed-fps 60 --path . \
  --script res://qa/steering_quality_contacts.gd
godot --headless --audio-driver Dummy --fixed-fps 60 --path . \
  --script res://qa/steering_grip_quality_test.gd
```

After native validation, the original actual Mobile cabin views and full-body
additive observer must be inspected for neutral/left/right steering, both hands,
torso, seating and release. The existing coarse mesh and static mirror surfaces
remain separate art limitations. A low contact number alone does not accept a
natural-looking hand, and this task makes no physical-device FPS claim.

## First native attempt, preserved rejection

Exact candidate `0bc00ee81aa4e9e0f9b1de6f8b18ebdba5dc0a5d` was exercised on
15 December 2026 with the verified official Godot 4.6.3 executable. The new
oracle started at 16:51:52.373684 UTC and reached its original 120-second outer
bound at 16:53:52.388141 UTC. After the triangle-oracle and actual 960-triangle
rim checks, Godot rejected the fixture's conditional untyped array assignment
to `Array[float]`. The coroutine stopped before any hand measurements, so this
attempt establishes **no palm/finger result**. It is retained as a rejection,
including the original script error and missing final native report.

The correction constructs the typed angle array directly and uses `assign`
for the two-angle resident cases. It changes no angles, contact thresholds,
runtime pose, imported model or existing gate. The repaired oracle still needs
its own actual execution before acceptance.

The unchanged retained steering gate then ran from 16:53:54.050966 to
16:53:55.369805 UTC: **90/90 passed, exit 0, no engine or resource errors**.
This is the wrist/limb/seat/release regression only; it does not replace the
unfinished palm/digit oracle or actual cabin inspection. Both processes used
`--headless --verbose --audio-driver Dummy --fixed-fps 60` and separate private
userdata. Full tracked source, raw assets, imported resources and the pinned
engine hashes were identical before and after each run.

Original receipts live under
`build/steering-grip/native-0bc-first/{skin-contact,retained-steering}/`.
The rejected raw log SHA256 is
`d875ddeb6e81b9878450972d9f56d8e340ad03d9da88ce2595378cfc068e6922`;
the retained 90-check report SHA256 is
`85975d853ff9f6bc64fea1936900cd35915a9be77871e06abfe6dc2eb2395f17`.

## Repaired fixture exposed an unreliable solid-sign calculation

The typed-array-only checkpoint
`5a038a69934c012231c4aff3d05a2c7cf04b4b9e` ran the full oracle from
16:55:29.524903 to 16:55:33.910842 UTC. It completed 104 checks with seven
failures, exit 1 and no engine/resource errors. All failures were left-hand
penetration classifications. The palm support/facing, five individual digit
contacts, opposition, phalanx lengths and release checks passed. This remains
a **rejected native result**, preserved with the original thresholds, raw
report and unchanged source/assets/import/engine receipts under
`build/steering-grip/native-5a038a-first/`.

Read-only inspection of the unchanged imported wheel found two twisted rim
faces, 430 and 435. The original tube generator switches its cross-section
reference axis at `abs(tangent.y) == 0.95`; those local faces are a real mesh
defect, left unchanged by this driving-pose task. The nearest face plane cannot
reliably determine solid membership near those concave edges. An actual
weighted-skin diagnostic point in the open wheel centre,
`(-0.121570, 0.039806, 0.007305)` in wheel space, was reported 41.94 mm inside
by that plane, while three independent rays through the same triangles had
zero intersections. The diagnostic reproduced four false left-hand signs;
it does not replace the native pose measurements or accept the artwork.

The corrected QA keeps the actual imported triangle distances and all selected
skin vertices. Solid membership now requires three independent ray-parity
results to agree, deduplicating only coincident shared-edge intersections.
Ambiguous classification fails explicitly. Topological edge closure, actual
tube-centre/near-surface interior controls, the central void, an exterior point
and the reproduced false-sign point are checked before the hands. No triangle
is excluded to make a hand pass; parallel-ray triangles follow the normal
ray/triangle intersection rule. The 2 mm penetration threshold and every
palm/digit/length criterion remain unchanged.

Every hand vertex records its position, nearest triangle point, unsigned
distance, old nearest-face sign, three ray counts, solid sign and ambiguity.
This preserves the original measurement for audit instead of erasing the
disagreement. Runtime, wheel geometry and all original 90/23-check gates are
unchanged. The corrected solid-membership oracle still awaits native execution,
and no palm-contact or Mobile art acceptance is claimed by these static checks.
