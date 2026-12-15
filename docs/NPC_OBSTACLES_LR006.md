# LR-006: physical NPC obstruction recovery

## Observed fault

The original shared `npc.gd` cleared a route after 1.4 seconds of blocked
walking and forced a new activity decision. That did not add the parked car to
the existing route. In the complete main scene, Kamol approached the unchanged
beach SUV, stopped against its physical side, then abandoned the original
destination at `(12, 1.51, 17)` and selected swimming instead. The car was not
moved, replaced, frozen or made noncolliding for this reproduction.

The local evidence is retained under `build/npc-obstacles/`: the accepted
`parked-car-before.json` distinguishes the actual failure from earlier rejected
fixtures that incorrectly relocated a rigid car or left a frozen actor's old
velocity active. The shipping car/controller was not changed for LR-006.
The unmodified parked-car and household observations, recorded source hashes
and their byte/hash receipt are also retained in `docs/evidence/lr006/` so the
original fault evidence survives removal of the temporary build directory.

An additional real household reproduction showed that a player 0.5 m in front
of Navruz caused the `yield` activity to replace his night route and release
`home_01_bed_1`. Both the route and furniture reservation now survive that
transient encounter. Danger, rain, night, hunger and explicit conversation keep
their existing priority and ownership transitions.

## Runtime changes

`npc_obstacle_steering.gd` supplies walking waypoints to the existing physical
body. It never writes a position, disables a collider, changes a collision mask,
unlocks a seat, grants a service, drives a car or selects a replacement activity.
Ordinary `move_and_slide`, acceleration, slope handling, imported animation,
water locomotion and door requests remain responsible for movement.

The helper probes the existing route, brakes for an obstruction, and builds a
small local grid using actual support rays and the current physics scene. It
rejoins an existing waypoint and retains the unchanged remainder of the route.
It waits when no supported route exists and checks again with bounded backoff.
Removal of a blocker can resume walking before a partial search finishes.

| Bound | Value |
| --- | --- |
| Grid | 25 × 25 cells, 0.75 m spacing, 9 m half extent |
| Concurrent searches | At most 3 across all local NPCs |
| Reserved physics queries | At most 48 in one physics tick across the helper |
| Sampling per active job | At most 8 cells in one tick |
| Floor-following body query | At most 8 slides; each reserves query budget |
| Native work budget | 1,800 microseconds **soft**, checked before queries |
| Failed-route retry | Gradually increases to at most 3.8 seconds |
| Local route | At most 96 points |
| Final durable route | At most 256 points, matching the existing save limit |

The registered jobs use weak references. Destruction cancels a partial search;
driver/replica suspension relinquishes its scheduler slot, and resumption
checks live collision data. Swimming and scripted driver ownership bypass this
walking helper. No LAN protocol or private-state format changed.

### Geometry and doors

An actual 11 cm blocker exposed two errors during implementation. Lifting a
test capsule by only 8 mm changed its contact normal from `y=0.698398` to
`y=0.724247`, crossing the actor's 45-degree walkable-floor threshold. The body
query now starts at the actual foot origin. Only locally validated detour
corners use a 5.5 cm arrival tolerance; the old 28 cm tolerance could cut a
validated corner back into the obstacle. Ordinary route and final seated
arrival tolerances are retained.

Body motion queries follow the measured support grade. They use
`PhysicsServer3D.body_test_motion` with the actor's real shapes and a
**query-only** list of the household doors that the actor can request. This
matches the raised planning query. It does not change the physical exceptions
or collision of those doors: the real leaf must open through the existing
passage request before the walker can cross. Car doors, other cars, walls and
low props remain obstacles. Without matching query exclusions, the retained
three-person porch test correctly failed because a closed entry leaf was
treated as a permanently blocked route before anyone entered its opening
range. That regression was repaired; the original assertions were retained.

The relevant native APIs are documented in the official Godot 4.6
[motion parameters](https://docs.godotengine.org/en/4.6/classes/class_physicstestmotionparameters3d.html)
and [motion result](https://docs.godotengine.org/en/4.6/classes/class_physicstestmotionresult3d.html)
references.

### Household tasks

The beach, village and rural selectors offer personal-space `yield` only to
an idle actor. A person with a route handles passing traffic physically. This
suppresses that candidate rather than returning early from all planning, so it
cannot hide rain, night, hunger or danger. `RuralLife.live_record` reads the
actual current route instead of an older periodic persistence snapshot.

## Native verification

The dedicated gate is `qa/npc_obstacles_test.gd`, marker
`OROM_NPC_OBSTACLES_OK`, with `build/npc-obstacles.json` and
`build/npc-obstacles.log`. The report records every assertion, sampled physical
traces, the engine version and SHA-256 for all nine declared runtime source
dependencies. `source_stable` must be true, the process must exit successfully,
and the raw log must contain no unexpected engine errors or leaked resources.
An early fixture incorrectly queried an off-tree temporary actor; its error
log was rejected and the fixture now creates a real tree node before that
query. A separate partial-search cancellation case now waits for genuinely
unfinished sampling before deleting its blocker; it does not rely on catching
the last validation instruction before deferred deletion.

The final native obstacle run passed **31 assertions** on the official Godot
4.6.3 Linux x86_64 executable. Its before/after executable digest is
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
The cases cover the untouched parked SUV, an actual keyboard-controlled player
entering a route, an 11 cm physical prop, managed navigation bounds, a fully
blocked room entrance, removal/resumption, real seated contact, real doors,
household task/preemption, simultaneous jobs, suspended ownership and teardown.
The observed maximum physical step was 0.03913 m. A software-host work slice
reached 34.945 ms in the final shared-host run (an earlier run recorded
10.062 ms); the 1.8 ms target is not a hard preemption guarantee or a
Galaxy A35 timing result. The hard query/concurrency limits remained intact.

Retained native tests passed without reducing assertions:

| Gate | Result |
| --- | --- |
| Original three-person porch crowd | 8 checks; all three assigned rooms reached, 5 real doors opened |
| NPC and remote swimming | 27 checks |
| Village household life | 35 checks |
| Rural population, service and ownership | 41 checks |
| Existing beach residents/weather behavior | 16 checks; all six actual room arrivals and weather transitions |

The second-day delivery failure from the older `2939` CI run is retained, not
relabelled as a pass. Read-only scanner diagnostics found the actual pedestrian
`bog_mavluda` on the loading approach. The pickup correctly braked for her; its
scanner, exclusions and stop policy were not weakened. An intermediate native
run passed the original 14 delivery checks with a real second circuit. The
final repeat on the completed steering source also passed all **14 checks**:
the second circuit finished at 430.13 simulation seconds, including one real
pedestrian stop, physical unloading and a staffed handoff. Its 142.75-second
local wall duration is not a device benchmark. The exact-source and executable
before/after hashes are recorded in `retained-final-delivery-source.json`;
that receipt, rather than the older intermediate run, determines acceptance.

## Reproduction and visual evidence

```sh
timeout 180 godot --headless --path . --fixed-fps 60 \
  --script res://qa/npc_obstacles_test.gd \
  > build/npc-obstacles.log 2>&1

godot --path . --rendering-method mobile --rendering-driver vulkan \
  --audio-driver Dummy --resolution 1280x720 --fixed-fps 20 \
  --write-movie build/npc-obstacles.avi \
  --script res://qa/npc_obstacles_capture.gd \
  > build/npc-obstacles-capture.log 2>&1

python3 tools/encode_product_video.py \
  --input build/npc-obstacles.avi --output build/OROM-NPC-obstacles.mp4 \
  --report build/npc-obstacles-media.json
```

The observer capture labels its arranged initial pose, goal, lighting and
stationary background actors. The SUV, walking, detour, collision, original
goal and engine mix remain real. It writes four native PNGs and a separate
`npc-obstacles-capture.json` report, using marker
`OROM_NPC_OBSTACLES_CAPTURE_OK`. Encoding cadence is not measured real-time
performance. The numerical audio check verifies the retained engine mix; it
does not certify a Galaxy A35 microphone or speaker.

The first observer movie was rejected because its fixture kept checking the
old goal after that task had already finished. Its raw samples show route
completion at frame 333, within 6.3 cm of the original goal, followed by an
ordinary next activity at frame 337. The full rejected AVI, PNGs, report, log
and source receipt are retained locally under
`build/npc-obstacles/rejected-post-arrival-capture/`. The fixture now ends goal
retention at actual first arrival and records its closing observation as a
separate phase. It retains every physical, camera, collision and source
assertion; it does not pin the resident to the completed task.

The corrected observer capture passed all **7 checks** and exited cleanly on
the same official engine, using actual **Forward Mobile / software Vulkan**.
The resident completed one detour and reached the original destination within
4.3 cm. Its maximum side offset was 3.064 m and maximum movement per recorded
frame was 0.05901 m. The unchanged physical SUV moved only 0.000340 m.
All four native stills were inspected: the actor remains visible, clears the
car, walks on supported terrain and reaches the original point. The report
and raw log retain the actual nine source hashes. The only runtime warning
was the MovieMaker low-free-disk notice; the recording completed without a
native error, truncation or resource leak.

`OROM-NPC-obstacles.mp4` contains **360 actual frames, 1280 × 720, 18.0 seconds**
at 20 encoded frames/second. The capture report counts 352 observed frames;
the additional eight are its explicit teardown frames after writing the
report. Arrival occurred at observed frame 332, followed by 20 closing frames.
The retained engine stereo mix has decoded RMS `0.014379 / 0.014648`, peak
`0.129886`, and zero samples at full scale. The 3,202,478-byte MP4 has SHA-256
`c7999d1c5ce75b5d9f0668bf9ceb63992e6a083dc82585b71898b30a97615906`.
The media report deliberately records no clean source commit for this local
worktree capture; the CI invocation supplies its exact checked-out SHA.

The exact-source Android workflow remains required before this work is
described as a delivered Android regression fix. No physical Galaxy A35 was
available in the local verification environment.

## Limits

This is bounded local repair, not an unlimited whole-world path search. A
sealed area or an obstacle larger than the local window can require waiting
or the existing legitimate higher-level needs decision. It does not walk
through people, warp to a room, force a driver through a pedestrian, or search
deep water as if it were dry ground. A newly moving obstacle can invalidate a
previously sampled route; collision remains authoritative and the next probe
rechecks it. The new source adds no downloaded art, voice, network endpoint,
permission or paid service.
