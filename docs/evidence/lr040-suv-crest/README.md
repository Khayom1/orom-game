# LR-040/048: Sarband stationary-road jounce response

**Source checkpoint only. No native acceptance yet.** Exact baseline is
`e9421b6f6cc0d0ed65f31fcba5396abb15728cd9` (integration review PR #30).
The unchanged rough gate is copied byte-for-byte from rejected PR #16 head
`343c689cbc0634976dd6ee91c612a6dca2f840ac`. PR #16 remains historical
and is not integrated; the Dehqon pickup and every other chassis are
outside this patch.

## Engineering change

The old damper samples chassis point velocity along its own up axis.
Short rising grades reduce the real clearance along the wheel ray before
the chassis moves appreciably upward. This delays support. In retained
historical test data, the SUV's first 5-tick vertical response was
0.232 m/s and front jounce reached 0.403 m. PR #16's plane-relative
damper witness reduced that to 0.276 m but still failed the original
0.22 m predicate and showed more nose motion. These are historical
observations, not results for this candidate.

On a stationary surveyed contact plane, the ray's distance derivative
is point velocity dotted with the normal, divided by the suspension
axis dotted with that normal. The radius offset is constant, so the
same derivative applies to spring length. A floor on the denominator
and bounded rate suppress oblique-face spikes. The last part of the
usable compression stroke adds smooth, compression-only damping, not a
hard bump impulse, a stronger rebound spring, extra rays, or a pose/
velocity lock. The original nonnegative and maximum wheel loads, tyres,
brakes, anti-roll, wheel/seat attachments and contact tests remain.
Animated/moving colliders and conveyors retain original behavior. Analytic
road-plane differentiation is an approximation on a seam or deformable
surface; actual tread, spring comfort and wheel force curves are not
represented by this four-ray chassis.

The choice to reserve deep stop support follows the distinction between
ordinary suspension and jounce support in the
[IMSD jounce-support bumper research abstract](https://imsd2018.tecnico.ulisboa.pt/Web_Abstracts_IMSD2018/pdf/WEB_ABSTRACTS/IMSD2018_paper_133.pdf#page=1).
No manufacturer's model or parameters are copied. API semantics are
from [Godot 4.6 PhysicsDirectBodyState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html#class-physicsdirectbodystate3d-method-get-velocity-at-local-position)
and [StaticBody3D](https://docs.godotengine.org/en/4.6/classes/class_staticbody3d.html).
A rough heave/pitch calculation was used only to rule out an exceptionally
stiff elastic bump stop, not as release evidence.

## Witnesses

Use native Godot 4.6.3, equivalent exact-source asset imports and separate
out-of-tree HOME/XDG directories. The stock witnesses write to ignored
`build/` paths; never package that content. On each exact checkout, stage
a byte-identical copy of the rough and the optional smooth-road QA scripts;
stock mix and representative assets must not vary between cohorts.

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/vehicle_rough_contact_test.gd
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/vehicle_suv_smooth_road_test.gd
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path . --script res://qa/vehicle_dynamics_test.gd
```

The rough witness demands an unchanged 0.22 m crest limit and a loaded
pickup approach above 5 m/s. That loaded pickup entered ~4.72 m/s in
both historical cases. Do not change the fixture, throttle, masses,
cadence, or criteria to manufacture acceptance. A separate benign terrain
witness limits the risk of tuning only for the retained rough lane.
No phone, release, BeamNG, force/comfort certification or real-vehicle claim.
