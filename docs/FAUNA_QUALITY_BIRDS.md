# FAUNA-04 — supported sparrow movement and feeding

## Acceptance state

This is an isolated **source checkpoint**, based on FAUNA-03
`1ad8cc555cf1c7b226aa51678bb8af42cd612149`. It is not native, visual, audio,
network or Android acceptance. No Godot parser, import, gameplay or renderer has
run against this bird implementation. The source checkout intentionally has no
prepared sparrow assets or import cache. The frozen goat source and its actual
lead-owned import receipt remain separate.

LEAD-FAUNA-017/020 grant `game/bird.gd`, new `fauna_quality_bird_*` helpers,
QA and tools, matching documentation and own coordination files. The six existing
states and seven existing bird registrations remain. No shared spawn, weather,
audio, save, player, vehicle or LAN file is changed.

## Product changes

### Flight, takeoff and landing

The old endpoint-driven flight now follows a quintic chord and a smooth arch with
zero endpoint velocity and acceleration. A controller evaluates intended motion,
then commits the transform actually accepted by collision queries. A blocked
step advances only its accepted fraction of flight time. A held bird cannot
finish a path merely because the wall clock elapsed.

Two cached body/head capsules cover the non-leg rest mesh. Translation checks
the original collision layers; upright yaw uses conservative cached boxes with
horizontal padding and exact vertical bounds. Other rotation can be deferred.
The caller respects the returned basis, even when translation reaches its goal.
This is a conservative rest-envelope contract, not coverage of every animated
feather or intermediate neck vertex.

After a bounded obstruction wait, the controller proposes an alternating lateral
waypoint with a small rise. The proposal moves nothing by itself: subsequent
steps pass the same sweep. The final intended destination remains private and is
retained behind the waypoint. Replanning is limited to one decision per 0.55 s.

A bird first restores an applied feeding crouch before starting its flight curve.
A real overlap check must accept the intended standing envelope before the root
rises. An obstructed stand-up retains the applied body/head pose and holds flight
time; blocked clearance retries are limited to10Hz. Ground idle also retains
the last failed clearance result between checks and holds its applied pose; a
frozen peck cannot earn consumption. A fresh successful check releases the hold. Actual behavior beneath a
low roof and after its removal remains a native acceptance item.

Approach begins sampling the actual target support before the curve ends. The
legacy 20 mm marker clearance is removed continuously. Body alignment follows
the observed normal, and feet unfold before touchdown. A final state change
requires an actual complete footprint and imported-skin contact, near-target X/Z
and supported root height. A missing rail causes a checked go-around. Intentionally
assetless original tests may use explicitly labeled logical support; that mode
never becomes imported-skin or feeding evidence.

### Imported skin and support

The existing MIT-licensed Microsoft Rocketbox sparrow is immutable:

| Input | Contract |
| --- | --- |
| Raw GLB | SHA-256 `7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947` |
| Geometry | 840 vertices, 1,242 triangles, one surface |
| Skin | 41 named binds and bones |
| Animation clips | No authored animation clips are added |
| Embedded/extracted image | SHA-256 `c0c4abdc042362259369f89d2616cbae5ee3ec4c56a06529a4ed5f81f54636c5` |

Calibration resolves named Skin binds to actual Skeleton indexes. It evaluates
weighted imported vertices in the actual mesh/skeleton frame, applying the world
transform once. Foot and bill observations come from that geometry, not from an
assumed export scale or visual target.

Support work is limited to two production rays per process frame. A six-call
cycle obtains two foot centres, all eight toe points, then refreshes the centres.
Cached records retain the body, exact shape owner, transform, resource identity,
collision layer, disabled state and age. Removing one rail shape invalidates
support even if its enclosing StaticBody still exists.

Stance changes rotations only. Authored bone positions, scales and the existing
HorseLink articulation remain. The knee pole comes from the imported calf/thigh
reference in the physical support frame. Both runtime and helper preserve the
horizontal heading while aligning to a slope; repeated projection cannot rotate
an oblique bird downhill.

Only requested visual scenes that are truly available can claim calibrated
contact. Explicit `visuals_enabled = false` uses logical support for original
headless contracts. Missing requested visuals remain unavailable.

### Feeding and drinking

Needs change through observed contact events. One grain reduces hunger by 0.035;
one sip reduces thirst by 0.055, at most once per actual peck cycle. These events
require stationary activity, complete skin contact and a final-pose physical
bill ray. The continuous need growth remains 0.006/s and 0.004/s respectively.

Both feeding activities use an 8 mm maximum crouch and a safe body lean. Dry
feeding and exposed-water drinking use different neck/head poses. A fresh ray
must establish that water is exposed below the bill; water below a dry deck
cannot be consumed through it. If the surface becomes covered, the same tick
restores the dry bill pose. Any fallback that changes bill X/Z defers all
consumption until the next ordinary tick provides a fresh ray at the new pose.

The shoreline search uses at most eight physical rays per activity decision,
with a maximum forward bracket of 0.80 m, seeking approximately 6 mm of dry bank
above the unchanged water authority. An analytic terrain gradient is only a
direction hint. Missing, steep or unsuitable physical support is not converted
into successful drinking by assigning an analytic height. Whole-world shoreline
arrival remains unverified by the isolated feeding fixture.

The surface cache requires the same activity, nonnegative age no greater than
0.10 s, and bounded root displacement. Replica animation uses the same bounded
pose-only surface sensor, without changing resources, goals, calls, RNG or root
position. An expired previous frame can be refreshed by one additional actual
intention ray, so the pose need not wait for a process interval below100ms. The
final posed ray remains mandatory for consumption. This source correction still
needs native low-cadence observation. Replica sensing never supplies authoritative
consumption evidence.

### Senses, calls and session transitions

The separate senses helper retains one strongest pending disturbance, applies a
bounded independently varied response delay, and expires stale evidence. Visual
perception uses a bounded candidate set and at most one line-of-sight ray per
perception update. Player, moving authoritative vehicle and optional accepted
observer candidates progress through a private identity-only fair queue;
every continuously eligible candidate receives a turn within eight eligible
opportunities, including when the strongest is occluded. The helper still
uses only current validated inputs and one ray per sample. Optional accepted
host-observer inputs remain distinct from sound playback.

Contextual calls use the three existing legal sparrow recordings and preserve
the current soundscape path. Nature mute/playback settings remain downstream;
logical events and audible output are reported separately. No new alarm
recording or subjective listening pass is claimed. See
`FAUNA_QUALITY_BIRDS_AUDIO.md` for the exact acoustic and adapter limitations.

Explicit authority transitions clear private pending events, contact/feeding
caches and path state even when the role repeats. The setter also sets processing.
Legacy shared code that only toggles processing remains compatible. A received
flight rebases from its actual transform and transmitted landing state. Only the
final destination behind an intermediate waypoint must be reconstructed from
existing ground, water or perch providers. A measured small crouch received
during takeoff is restored before flight. Replica near-zero-progress flights also
classify a physically supported small crouch for presentation, without moving the
received root. Exact phase continuity still requires combined LAN acceptance.
Ground activities receive a fresh goal
at their actual position instead of retaining a previous session's private goal.

The legacy wire already carries `landing`; this source does not add or remove a
wire field. An explicit shared role callback, host observer provider, typed
disturbance bridge and remote call delivery remain lead-owned proposals in
`coordination/proposals/FAUNA-04.md`. A same-process handoff fixture is not a
two-process network pass. In particular, exact host peck/wing phase and the
private ground-pose hold are not transmitted by the legacy row; their combined
replica presentation remains an explicit acceptance limitation.

## Source findings preserved

Independent weighted-skin math used the pinned raw model without importing,
modifying or copying it into the new checkout. These are static feasibility
results, not engine observations:

| Finding | Consequence |
| --- | --- |
| Using the currently posed knee as the bend pole placed a mixed lower-leg vertex about 10.897 mm below ground at the examined peck | Use the imported reference pole and measure lower-leg skin independently of foot pads |
| An earlier body lean could put the breast below ground despite exact ankles | Retain the safer Spine -0.45 / 8 mm crouch combination |
| Fixed safe neck/bill geometry has an unrestricted maximum drop of about 9.670 mm | Reject the proposed 13 mm bank instead of stretching bones or forcing a successful test |
| The selected 6 mm bank pose clears sampled dry regions across the examined coupled peck samples | Keep the candidate for actual skin/render acceptance; neck flexion appearance is still pending |
| Changing a fallback bill pose after casting its ray can credit an old solid | Defer consumption until the next fresh final-pose ray |
| A received fly state can still contain the applied takeoff crouch | Recover the measured pose before starting the rest-envelope sweep |
| Ground goals are absent from legacy bird rows | Rebase the private goal to the received root on authority gain |
| Foot support alone does not establish stand-up headroom | Require a real standing-envelope overlap check |

Static source artifacts remain under
`/home/agent/orom-fauna-03-evidence/queued04-readonly/`. Rejected source proposals
are retained; none is labeled as a native failure. The full-skin feeding fixture
will inspect actual imported geometry at bounded same-frame checkpoints.

## Budgets and original contracts

| Work | Source bound; actual cost still pending |
| --- | --- |
| Flight step | At most four overlap queries, two casts and one contact query |
| Ground support | At most two rays per process frame |
| Idle ground motion | Unchanged checks at 10 Hz; walking/changed transforms checked |
| Blocked standing clearance | At most 10 Hz |
| Perception | 0.30–0.45 s cadence; at most one LOS ray per update |
| Candidate inspection | At most four observers and four vehicles in the senses helper |
| Vehicle list refresh | 0.6 s, at most sixteen retained candidates |
| Feeding surface | One final-pose ray; at most one extra intention ray when the current drink surface is stale |
| Shore decision | At most eight rays; 0.80 m bracket |
| Distant inactive pose | 10 Hz beyond 23 m; active contact/flight stays responsive |
| Whole-skin QA | At most six 840-vertex scans in the feeding fixture, never production work |

No triangle, texture, material, bird-count, voice-pool or collision-layer expansion
is introduced. Bounds do not establish a speedup or acceptable mobile cost.
LR-022 physical A35 30 FPS acceptance remains with integrated device testing.

Existing `living_world_test.gd`, `residents_test.gd` and original shared-object,
save, LAN and audio contracts remain unchanged. New tests are additive:

- Flight: real collider layers, side obstacles, initial overlap, excluded RID,
  stationary yaw above a real floor, deferred rotation, held-path clock and release.
- Contact: actual named skin on flat/slope/oblique slope, eight independent toe
  rays, lower-leg skin, original Lodge rail and removal/restoration of its shape.
  An additive real-ceiling scenario observes crouched takeoff, captured legacy
  role replay, held flight time and ordinary departure after ceiling removal.
- Senses: delayed/strongest events, real wall occlusion, actual player approach,
  logical calls under muted playback and authority rebase using legacy fields.
- Feeding: two ordinary twelve-second windows, positive feeding under a10FPS
  work cap and negative controls under60FPS; actual mean positive process delta
  must be at least90ms, with no fixed-FPS override. Real +6mm bank, dry cover,
  incomplete footprint and same-frame needs/events/bill/toes remain mandatory,
  with at most six full-skin readbacks without pose writes. This is cadence
  correctness, not a device speed measurement.

The launcher preserves the original 90 s living-world and 150 s residents
commands. Each new gate has a 90 s child bound and 125 s admission requirement.
The original two-process shared-object path is explicitly prepare-only here
until its full existing runner is assigned; no single-process substitute counts.

## Next verification

Publish the scoped source and prepare a private, exact-input sparrow import only
after a fresh resource grant. Preserve the official Godot 4.6.3 executable,
raw GLB/image hashes and source/destination MD5 records. Future preparation must
create `build/.gdignore` like the unchanged Android workflow before importing;
existing evidence is retained. The omission in the older goat local import
explains why old build PNGs were imported, not the cause of any external SIGKILL.

Use `python3 tools/fauna_quality_bird_validate.py --help` for the committed
gate/slot interface. Prepare-only is safe; native execution additionally requires
the exact committed source, private imported dependencies, a fresh empty output,
an explicit named grant and enough remaining time for the whole original bound.
Do not reuse an expired slot or treat source review as parse acceptance.

After native correctness, capture actual takeoff, flight/glide, supported
landing, feed/drink, adverse weather, flock recovery and final sound output.
Inspect the footage, compare bounded query/animation/audio costs, then run the
original integrated save/LAN/Android gates under the lead. Listening, A35,
commercial readiness and AAA-quality aspirations remain explicitly unaccepted.
