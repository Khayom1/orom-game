# LR-070 · Determine when a full-radius wheel physically reaches a finite road

**Diagnostic source checkpoint; no native receipt yet.** This is a separate
isolated physics observer on exact review base
[`e9421b6` (#30)](https://github.com/Khayom1/orom-game/pull/30).
It does not add wheels, use a hidden collision assist, change forces,
change any production chassis, touch the #16 witness, or promote #48.
It is not a reproduction of #48's entire uphill/downhill time history.

## Actual geometric hypothesis

Stock Sarband casts one center ray along suspension travel and subtracts
the same 0.44m radius even when the road is oblique. With a .66m maximum
stroke its stock axial ray reaches only 1.10m. On a stationary flat plane
with normal `n` and suspension up axis `u`, a rigid sphere center is at
contact when its normal separation equals the radius. The corresponding
axial radius is `R / dot(u,n)` for a positive dot. At the old fixture's
0.55m rise over 2m the dot is approximately 0.9642054; finite top-face
geometry can permit reach through 1.1163343m on a centered position.
The new native witness positions an original finite road at 1.109m
axial distance: the stock ray is 9mm short, while the physical sphere at
full droop geometrically reaches by about 7.07mm normal distance. At zero
relative speed the contact length is still about .65267m, beyond
Sarband's .54m spring rest length, so the nonnegative stationary spring
term is **zero**. The source does not inject even that force.

A sphere is a diagnostic geometric proxy, not a dynamic pneumatic
tyre. It can overestimate contact on shoulders and sharp features.
Whether this effect matters on the stock harsher crest needs an actual
band of in-motion reach, positive normal load, and a matched full-vehicle
record. The held [#48](https://github.com/Khayom1/orom-game/pull/48)
instead showed a real different result: 18→26 ticks below four stock ray
contacts while compression decreased .40258→.27375m. These numbers
do not isolate the present geometric mechanism or certify a solution.

## Native receipt contract

- The real Godot queries use stock constants, finite native colliders,
  and no added range beyond the stock suspension's wheel-center travel.
  The tool distinguishes fixed slope reach, true beyond-range and
  finite-edge misses, ordinary flat negative/positive controls, motion/
  animatable exclusion and start-overlap with a vertical wall.
- The explicit overlap query is necessary because `cast_motion`
  does not report shapes already overlapping at its start. A bounded
  in-stroke native rest query supplies a genuine collider and normal,
  rather than extrapolating an infinite plane through edges or gaps.
- A paired real dynamic sphere proves solver contact on the slope
  relative to an otherwise-identical layer-disabled gravity control.
  Neither body receives a programmed supporting force; they do not use
  a modified vehicle. This is not a suspension or tyre benchmark.
- Reproduce at 60 and 30 Hz with the same committed bytes and pinned
  official Godot 4.6.3. No new licensed art or GPU is required; the
  real Sarband chassis is not instantiated. Keep distinct synthetic
  `HOME` / `XDG_DATA_HOME`; the file is `user://lr070-tyre-reach.json`.

~~~sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path /path/to/exact-checkout --script res://qa/lr070_tyre_reach_probe.gd
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path /path/to/exact-checkout --script res://qa/lr070_tyre_reach_probe.gd -- --30hz
~~~

## Original references, not copied content

- [A.J.C. Schmeitz, TU Delft, doctoral dissertation, 2004](https://resolver.tudelft.nl/uuid:d369bfac-4d8a-465c-a194-864bbe87d8e8):
  the original tyre enveloping model motivates separating finite road
  geometry and load response. The work is copyrighted; no model, test
  data, equations from its implementation, or illustrations are copied.
  This packet derives elementary sphere/plane geometry independently.
- [BeamNG official Pressure Wheels](https://documentation.beamng.com/modding/vehicle/sections/wheels/)
  and [soft-body overview](https://www.beamng.com/game/about/physics/):
  load/slip response and the geometrical pressure-wheel model are distinct.
  No proprietary configuration, mesh, class constants, or parity claim.
- [Godot 4.6 direct physics queries](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectspacestate3d.html)
  and [ShapeCast3D](https://docs.godotengine.org/en/4.6/classes/class_shapecast3d.html):
  documented collision query semantics and shape-sweep cost. No extra
  sweep is added to gameplay, and headless QA cannot establish mobile FPS.

No claims of installed improvements, realistic tyres, Android FPS or
release. A future gameplay proposal needs unchanged baseline gates,
normal-load evidence, and safe scope/CPU review.
