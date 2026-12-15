# FAUNA-05 — herd spacing, moving vehicles and refuge continuity

## Current acceptance boundary

This is a separate source implementation under LEAD-FAUNA-023. It starts from
frozen03 source `1ad8cc555cf1c7b226aa51678bb8af42cd612149` on
`parallel/orom-fauna-herd`. No asset, import cache, Godot parser or native
execution has been prepared in this checkout. Source review and bounded Python
controller checks do not establish animal behavior, visual clearance or cost.

Original03 retains its actual import, 40 posed PNGs / 98 assertions and original
fauna18/18 and WORLD18/18 results. Those results do not validate05. Corrected bird04 source
`586871d3` remains on its separate branch. The unbuilt ear/horn/hoof proposal
`dbc1feb7` also stays separate; this branch neither consumes nor regenerates it.

## Product changes and retained contracts

The product changes are confined to `game/rural_fauna.gd`,
`game/rural_goat.gd` and `game/fauna_quality_navigation.gd`. Four existing
pasture IDs and the complete version1 serialized row remain unchanged. Short
waits and side steps are private manager intentions; they do not replace a
goat's durable destination, activity, needs, identity or save representation.

The existing physical support capsule, floor snap, collision masks, support
sampling, gait, sound pool, refuge geometry, terrain provider, authority and
save/LAN protocol remain. The original movement, flee, turn and lifecycle
fixtures retain their disclosed route adapters. Optional new manager
capabilities must not break those adapters, while actual RuralFauna uses the
full new peer admission. Every original test and its deadline remains intact.

### Moving-vehicle observation

At the existing decision cadence, the manager reads actual authoritative,
unfrozen rigid bodies and their measured velocity. It examines a bounded
candidate set and retains at most four nearby moving vehicles. Geometry comes
from actual enabled chassis and owned panel collision shapes, including the
six separate panel bodies, current suspension/hinge transforms and the shipped
vehicles' custom centres of mass. Loaded pickup geometry requires up to24
enabled boxes; the SUV has14 across its chassis and six leaves.

Their projected extents include a finite angular-motion allowance. Continuous
two-dimensional separating-axis arithmetic estimates a contact interval over
2.8 seconds. A path ending at a short goal is also checked after it stops;
the prediction must not treat a short escape as an endless ray. Current cache
age, body lifetime, authority and finite values are revalidated.

Exposure uses both the proposed route and current measured motion. A live
authoritative body supplies its real physics velocity; a logical row supplies
the existing row velocity. Navigation waiting also adds a stationary case.
After the six peer decisions, one final pass checks any non-vehicle intention:
a newly selected herd wait must not leave an animal in a vehicle's path merely
because its earlier desired route was clear. Vehicle responses remain protected
from peer replacement, with at most one escape selection per row per decision.

When stopping prevents a crossing conflict, the animal waits briefly. When a
vehicle still threatens a stationary or already-arrived animal, it considers
supported side steps on both sides, with bounded distances and speed. A retained
side step is checked again against all retained vehicles. The original activity
continues after the temporary intention clears. Physical navigation and
collision remain active throughout. A blocked route is exposed as blocked;
there is no separation teleport or fabricated arrival.

The rectangular animal prediction includes the rest nose/torso extent and a
planning margin. It is a planning aid, not an imported-skin collision shape.
Unsupported or incomplete vehicle geometry is outside this proposal's proven
coverage. Shipped-vehicle native behavior still requires the actual fixture.

### Herd and refuge movement

All four rows are snapshotted before shared decisions or far-row integration.
There are at most six peer pairs. Bounded arithmetic considers current motion,
arrival stopping and the same temporary intentions. A short follower brake
is preferable while its leader is opening space. A conflicting animal can take
a bounded side step; retained choices avoid changing direction at every tick.
Urgent vehicle movement has priority over ordinary peer yielding.

Near-body translation and turn admission use actual current peer transforms.
Far-row movement uses a shared step reservation so two separately accepted
endpoints cannot both spend the same free gap. Near/far handover keeps the
same row, needs, goal and original64/76 metre residency hysteresis. Private
intentions and reservations are cleared on retirement, restoration and
authority changes; they are not replicated as a new wire format.

The torso planning capsule is derived from the actual pinned03 rest anatomy:
radius0.28m around the local segmentZ[-0.40,0.43]. It encloses the reviewed
torso projection, not every articulated head, horn, ear, leg or hoof pose.
Original individual refuge goals now retain their separate ingress lanes.
The original full-main80-frame refuge requirement is unchanged; the new
longer scenario fixtures cannot substitute for it.

## Explicit work bounds and limitations

| Area | Bound retained or introduced |
| --- | --- |
| Durable animals | Four original IDs and version1 rows |
| Moving-vehicle candidates | At most16 inspected, at most4 retained |
| Enabled physical vehicle boxes | At most24, with at most6 owned panel bodies |
| Vehicle horizon / cache freshness | 2.8s / no older than0.5s |
| Peer decisions | At most6 pairs per shared decision |
| Vehicle exposure checks | At most2 passes ×4 rows ×4 vehicles ×3 time evaluations;96, alongside bounded escape-candidate work |
| Original navigation | 169 cells, one active job,40 reserved physics queries per frame |
| Existing sound pool | At most4 voices; original retirement and cooldowns |
| New prediction and peer admission | Bounded arithmetic; no new physics query |

The original navigation budget bounds that navigator's work. It does not prove
that the additional manager arithmetic is free or that the whole game meets a
frame budget. A comparable native run and eventual physical Galaxy A35 evidence
remain necessary. Software/headless fixture cadence is not device FPS.

The previously observed tilted sole bearing and idle gait recomputation are
still separate open findings. No gait or foot IK change is hidden in this
checkpoint. Skin projections below cover the torso only; complete body/hoof
collision, sustained locomotion on slopes and visual contact require their
original movement/contact captures. Player response, drinking, changing
weather, cold save and actual two-process authority remain required regression
work; the lead owns combined-world and protocol acceptance.

## Additive native fixtures

`qa/fauna_quality_herd_spacing_test.gd` defines five disclosed worlds: opposing
routes, simultaneous refuge travel, staggered approach distances, real
64/76m unloading/reentry, and an actual removable barrier. Initial rows,
weather, observer moves and barrier removal are explicit fixture inputs.
After each start, ordinary controllers move the animals; no private arrival,
position, velocity or bone pose is forced.

Its independent witness selects2,444 indexed vertices from the actual imported
goat torso. It resolves real Skin binds, rest transforms and current skeleton
poses. It records world XZ hulls with height bounds, actual support-capsule
separations, native slide contacts and real vertices entering the removable
box. Two distinct12-step observations are required for the persistent5mm torso
projection criterion. Additional same-frame snapshots cannot manufacture
persistence. A convex projection is conservative and does not prove full solid
mesh, all articulated extremities, GPU skinning or continuous-time clearance.
The first count/bounds calibration also does not replace actual source/cache
MD5 binding in the parent controller.

Before either ordinary SUV world, `qa/fauna_quality_herd_decision_probe.gd`
defines twelve component checks using three synchronous calls to the actual
production planner. Its two cases isolate a desired-safe route with zero
current motion, and a desired-safe route made unsafe by the ordinary peer
planner's own wait. Four synthetic version1 rows and one actual owned box with
declared velocity are explicit inputs. Current velocity in these component
cases uses the logical-row fallback; no moving body or physics frame is
simulated. Required responses are bounded, moving vehicle escapes whose
predicted path is clear. The helper retains all durable rows, records both
cases, and requires immediate owned-node removal with zero frame advancement.
Its full result and twelve checks enter the same source-bound report and are
saved before physical setup. It does not establish actual driving avoidance.

`qa/fauna_quality_herd_vehicle_test.gd` then uses two fresh worlds, a travelling or
arrived animal and the shipped SUV. After disclosed setup, only ordinary
accelerator, steering and brake inputs drive the car. Every enabled focus
animal shape and all14 SUV chassis/panel boxes are checked through independent
geometry and native overlap/contact observations. A frozen query at the real
goal must actually be crossed, proving a nonvacuous threat. Passing requires
ordered approach, crossing, recession, whole-vehicle clearance, normal braking
and sustained return to the original durable goal. It does not claim full-skin
clearance from the small support collider.

Both scripts preserve four identities, actual source/cache hashes, physical
support, resource bounds and retirement. Their output tags are fresh and old
final/progress/partial paths are refused, including existing directories.
They publish atomic progress, final checks and a completion record binding the
final report hash. Failed or interrupted evidence is retained.

## Controller and next execution

The two new gates are additive in `tools/fauna_quality_surface_verify.py`:
`herd-spacing` retains125s native /160s admission with fixed60 simulation;
`herd-vehicle` retains150s native /185s admission with ordinary60Hz physics and
max_fps60. Both retain the bounded owned-group release procedure. Original ten
gate definitions, assertions, timeouts and prior-report restoration remain
unchanged. A new gate never clears a previously used tagged evidence path.

`qa/fauna_quality_herd_launch.gd` binds the actual parent launch manifest to
the script's report. Godot consumes engine flags, so its reported command-line
arguments alone cannot establish absence of fixed-fps. The parent records and
executes an exact argv, checks source and private inputs again immediately
before launch, then verifies the same manifest hash and every reported input
after release. Spacing and vehicle timing modes cannot be interchanged.

Next steps require a coherent published source, explicit review of the private
input preparation, actual raw/import/MD5 proof, and a fresh named engine slot.
No source checkpoint, passing controller test or elapsed wall clock grants one.
Original03 unfinished native work keeps its priority. No shared code, paid
runner, duplicate broad CI, new external session or owner action is requested.
