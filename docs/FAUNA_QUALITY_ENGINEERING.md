# FAUNA-01 — anatomy, supported gait, behavior and restrained audio

This is the isolated `parallel/orom-fauna-quality` candidate from game baseline
`1cefb799ad4b6519b02ead0aded31d546c5cdf31`. It preserves the four existing pasture
identities, their version-1 payload and the original main/save/LAN interfaces.
It is a scoped engineering candidate, with integrated Android acceptance left
to the delivery lead. The latest exact source and acceptance state live in
`coordination/status/FAUNA-01.md` and the eventual handoff.

## Product changes

### Goat geometry

The original procedural Blender source now authors flat cloven toe wedges,
visible clefts, coronets/dewclaws, less cylindrical legs, a narrower muzzle and
nasal bridge, and clearer shoulder/withers planes. Quiet dorsal, flank and face
markings replace repetitive body bands. This retains the project's stylized
visual language; it does not claim photorealism or a scientifically identified
breed. Eyes, nostrils and the curved mouth seam are fitted to the final smoothed
head surface and use compatible head weights. Their earlier disconnected
appearance was found in actual Mobile renders and corrected before this model
checkpoint.

| Exported property | Baseline | Candidate |
| --- | ---: | ---: |
| Triangles | 11,834 | 9,640 |
| Vertices | 6,477 | 5,170 |
| GLB bytes | 492,308 | 395,492 |
| Bones | 15 | 15 |
| Material surfaces | 2 | 2 |

The joint records and decoded inverse bind matrices match the baseline exactly.
The muzzle marker and four local sole centers remain compatible. The sole
vertices are coplanar and rigidly attached to the original lower-leg bones;
the solver adds no bone or scale animation. Model/recipe/shader hashes, export
counts and geometry assertions are recorded in the existing Fauna manifest and
provenance files. The asset is original procedural CC0 work with no new external
input. Current GLB SHA-256:
`eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3`.

### Supported movement and head contact

`fauna_quality_gait.gd` drives a four-beat step cycle from actual capsule travel,
including actual guest interpolation. It rays against real registered ground
and building collision, locks stance targets in world space, and solves the two
existing bones per leg toward each virtual sole. Four support heights align the
visual body with the local slope. A small body lowering allows fore/aft reach
without scaling bones; the retained lower-leg toe plane receives a second
bounded correction when necessary.

The support sample cadence is 0.10/0.28/0.50 seconds across near/mid/far ranges.
Planning and landing add bounded rays; diagnostic totals include those rays,
not just the periodic sampler. A missed landing cannot generate a successful
touchdown or a hoof cue. Locked contact normals remain separate from prospective
ground normals. Constant sole-corner transforms are cached during setup.

Hidden travel and temporary loss of support invalidate old world locks. The
first reacquisition pose does not consume accumulated hidden travel as an
instantaneous step. Unsupported art-only fixtures keep the authored rest frame
instead of projecting onto a guessed layout altitude. Stops settle raised feet
before holding still. Existing visibility and shadow-distance limits remain in
place; hidden animals add no gait support queries. Ordinary distant animation
retains its 0.10-second threshold. Fast movement inside 36m uses a 0.05-second
threshold, subject to the actual available render cadence. A measured elapsed
travel allowance prevents ordinary 2.2m/s fleeing from looking like a teleport;
it remains capped at 0.495m. A newly planned swing consumes only subsequent
travel, not movement already completed before lift-off.

The unchanged native fixed24 regression reproduced this defect on 25c6943:
4.4067m of supported travel at 25.026–25.591m observer distance caused 16 resets
and zero touchdown callbacks. The correction preserves that exact motion and
passes 8/8 unchanged checks: zero resets, 27 actual supported callbacks, 77 rays
(previously 80), 141 solves (previously 112), and 0.02627m maximum target error.
At this cadence the threshold yields 12 actual poses per simulated second;
neither that number nor the fixed simulation rate is a performance benchmark.

The first complete main movie then exposed a different turn defect that the
straight-route gates did not cover. At a refuge turn, an evaluated sole missed
its target by 0.324575m, and the old pre-solve hook could report a landing while
the hoof remained 0.256667m away. A new fixed15 native regression reproduces the
turn with the actual imported rig/capsule and 16 authored bearing vertices per
hoof. The RED run fails reach, planted XZ, lift-off penetration and callback
contact. The corrected run passes the same ten checks with the identical
3.897534m trajectory and 1.978057-radian heading change: target error falls from
0.250891m to 0.071640m, planted XZ from 0.115128m to 0.000252m, and all 27
callbacks correspond to actual bearing contact. Minimum bearing clearance is
-0.008787m within the unchanged -0.018m tolerance, not a zero-penetration claim.

Current stance reach is checked in all directions. Normal future landing reach
uses the predicted hip at touchdown, retaining useful stride lead. Affected
feet take short corrective steps from their last evaluated soles; a turn never
resets all four locks or moves the authoritative capsule. Toe/heel clearance
continues through lift-off, with conservative authored sole bounds and at most
two IK solves per foot. Support is provisional until the evaluated hoof passes
separate XZ and sole-plane contact checks; only then is the anchor committed and
a hoof event emitted. The turn fixture observes 28 corrective steps, three
replans and 22 rejected provisional contacts, with a peak of seven support
queries/eight solves in a pose. These costs remain explicit for the full main
replay and matched profile; they are not assumed free.

Graze/drink head articulation remains compatible with the original rig. Small
bounded gaze, ear and tail motion adds individual variation. A damped neck
correction uses the evaluated muzzle and surveyed water height after slope
alignment. It changes only the visual neck angle. The original manager still
requires actual water contact before reducing thirst.

### Decisions and local obstacle avoidance

The existing manager keeps a chosen goal until physical/logical arrival and
starts the dwell interval on arrival. Night, rain and high wind choose the
existing real pasture refuge. Escape goals persist briefly instead of changing
every decision tick, including a finite direction when person and goat centers
coincide. Far travel validates dry ground, slope and the refuge opening.

The new local planner samples actual physical obstacles, including a parked SUV.
It uses a bounded 13-by-13 grid, at most one active search, a shared 40-query
reservation per physics frame, 12 sampled cells per decision slice, and at most
48 waypoints. Its 2,200 microsecond work target is a **soft** slice budget, not a
guaranteed wall-time maximum. Diagnostic peaks expose overruns. Wider or blocked
routes wait/retry while preserving the goal; the controller never teleports the
goat around an obstacle. Cached steering reads do not repeat the physics search
on every body frame. Save rows and network schema have no planner fields.

### Audio

Nine finite original synthetic cues add restrained bleat-like calls and
split-hoof contacts. They use real spatial players, existing Nature/Effects
volume buses, bounded obstruction rays, per-ID cooldowns, distance limits and a
four-voice pool. Hoof events use actual successful gait landings. Night/rest,
drinking/shelter and strong weather suppress discretionary calls. Guest audio is
cosmetic and never becomes simulation authority. Pause preserves the native
playback; retirement fades/stops sources and releases native references.

These are **authored synthesis, not field recordings**. Native PCM/mute/distance/
pause/lifetime checks establish behavior, not subjective naturalness or physical
phone loudspeaker quality. See `FAUNA_QUALITY_AUDIO.md` and the included
CC0 license/manifest. Exported notice inclusion is a precise lead-owned proposal.

## Reproducible verification

Use the official Godot 4.6.3 executable with SHA-256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
The supplied system 4.7.2 engine is not the acceptance runtime. An old local
4.6.3 binary failed its hash and crashed even on `--version`; a separate verified
copy was extracted from the intact official archive. No foreign working tree,
`.godot` directory, or uncommitted code was reused. The two own checkouts retain
independent imports and baseline geometry. Missing ignored source asset caches
were copied without overwriting tracked files and passed the original manifests.

`tools/fauna_quality_verify.py` runs selected original/new gates sequentially,
refuses the wrong engine, records commands/exit codes/timeouts and runtime-source
hashes, and preserves only fresh generated outputs in a new attempt directory.
It does not modify or replace the original workflow or tests.

```sh
python3 tools/fauna_quality_verify.py --godot /absolute/godot-4.6.3 \
  --only fauna,world,motion,turn,flee,behavior,lifecycle,audio --label native_attempt_01
python3 tools/fauna_quality_verify.py --godot /absolute/godot-4.6.3 \
  --only cold-save,session-save,lan --label persistence_attempt_01
```

The deterministic motion/turn/flee/behavior/lifecycle fixtures use accelerated fixed
simulation. Audio uses real mixer wall time. The unchanged cold-save launcher
uses two actual native processes; the unchanged LAN launcher uses two full
production scenes over loopback ENet. They are not mocked transport tests.

The matched motion fixture uses actual CharacterBody collision and the imported
skeleton on a disclosed flat/cross-slope patch with a straight-route adapter.
Baseline slope walking reached a sole-center penetration of 0.07654 m and idle
markers ranged from -0.06117 to +0.09084 m. The initial corrected run measured a
minimum walking clearance of +0.00398 m and maximum planted-target XZ error of
0.00612 m on that same slope. These are sole-center marker measurements, not a
claim that every skin vertex is always in contact. Final source-bound reruns and
their raw per-frame records are required in the handoff.

## Render/profile evidence and limits

The unchanged art capture supplies actual native before/after views of the
authored shapes; it is a posed art fixture. The new capture uses the assembled
main scene, four stable IDs, ordinary goat controllers and real streamed
collision. Every initial goal/needs, observer/camera cut and climate fixture is
disclosed. Its anatomy, flat/slope walking, real bank drinking, weather refuge,
night and far/reentry segments save original images, raw observations and hashes.
The 15-fps movie is an encoding choice, never performance evidence. The strict
launcher records immutable native argument arrays and hashes. MovieMaker logs,
the actual AVI stream header/audio stream, and measured process-delta records
are retained separately; a runtime argument query cannot prove consumed engine
flags. Run each attempt with a new tag:

```sh
OROM_GODOT=/absolute/godot-4.6.3 VK_ICD_FILENAMES=/absolute/lvp.json \
  python3 tools/fauna_quality_render.py capture --run candidate01
OROM_GODOT=/absolute/godot-4.6.3 VK_ICD_FILENAMES=/absolute/lvp.json \
  python3 tools/fauna_quality_render.py profile --run candidate01
```

The separate baseline worktree uses these identical three tooling files with
`--before` and a fresh run tag. `--preflight` checks only eight native timing
frames; its result is not full scenario or performance acceptance.

The separate profile refuses MovieMaker/fixed-FPS. It measures monotonic rendered
frame intervals on the same focused four-goat Layout patch, with matched camera,
lighting, routes and LOD distances. It reports raw intervals, process/physics
monitors, primitives/draw calls, memory and measured AI/gait/audio counters.
Different controller arrivals are disclosed. Performance primitives include
passes and are not unique asset triangles. Software Mobile/Vulkan results on
llvmpipe describe this host; they establish neither causal device speedup nor
Samsung A35 acceptance. Final whole-world Android, signing/ABI and soak gates
remain unchanged and belong to the integration lead.

Two earlier 17-check profile reports are rejected as matched comparisons:
an unqualified `seed(walking)` invoked Godot's global random-seed function, so
the intended idle/walking fixtures were never applied. The corrected helper is
explicitly `self.apply_fixture(walking)`; new checks require all four IDs,
authored routes, actual declared activities before/after measurement, physical
idle stability, and arrival-triggered route updates. Wrong-backend and knowingly
overlapping attempts are also retained but excluded. Static memory observations
include retained QA dictionaries and therefore do not isolate a runtime leak.

LR-022 reports owner-observed 10–20 FPS in source16 Android fog/village scenes.
That report is a physical-playability concern, not reproduced device telemetry
here. Scoped Fauna costs must remain explicit before integration; the lead owns
shared village/fog/Android profiling. A sustained playable 30 FPS is the mobile
target, with actual physical A35 acceptance still pending.

## Failure preservation and current scope

### Cleared temporary obstruction — full-main failure and bounded recovery

The complete `d9fbc218` main capture `candidate03` is **FAILED 96/98**,
despite passing the new full-framing and evaluated-foot audits. In the rain
approach, goat04 stops near `(357.363,1370.310)` for roughly four simulated
seconds, then resumes. The other three goats reach cover; the original
80-frame refuge check and its dependent night check correctly fail. The movie,
all27 originals, per-frame trajectory and exact source are retained unchanged.

The active navigation search previously sampled/validated its entire bounded
grid without rechecking a route vacated by a temporary blocker. A new native
regression uses the ordinary authority manager, all four imported goats and a
real removable cross-barrier. Removing that collider after search starts
reproduces the unnecessary wait: **18 decision ticks /237 physics ticks /
3.950 simulated seconds**,350 navigation queries by resumption. The animal is
never repositioned after initial placement, and the destination is retained.
This fixture models a temporary obstacle; the original goat-pair interaction
still requires the full-main replay.

While an existing search is active, the helper now rechecks its ordinary
0.9m direct horizon (1.15m for fleeing) using the same raised capsule and actual
body-motion validation. A clear result cancels only the obsolete search and
resumes ordinary movement. Blocked routes keep sampling; unavailable budget
defers work. The shared40-query reservation,169-cell grid,12 cells per slice,
one active job and2200µs soft budget are unchanged. `cleared_routes` is a
disposable diagnostic counter, not a new save/LAN field.

The regression passes **10/10** after the correction: **1 decision tick /
16 physics ticks /0.2667 simulated seconds**,3 queries by resumption, one
cancelled obsolete search and no unnecessary detour. All identity, collision,
original-goal and resource-bound checks pass. RED/GREEN executable QA and
thresholds are identical; two explanatory comments were added after RED and
both exact file hashes are preserved. The unchanged20-check behavior gate also
passes, retaining its1.476m parked-SUV detour, two real detours and16.06mm maximum
physics step. Native wall time is not the fixed simulation's elapsed time.

### Source-bound six-scenario profile checkpoint

`baseline05` on exact1ce and `candidate03` on exactd9 complete65/66 checks with
identical authored routes, camera/observers, settings, fog recipe and tooling.
They include near rest/walk, mid walk, zero-body far logic, fog walk and the
actual near-remote observer union while the local camera/ear stays far. Each
retains60 raw monotonic rendered intervals. These reports predate the temporary
obstruction correction above and are not relabeled as its final profile.

The far images are byte-identical and both contain zero physical goats, yet
observed p95 changes128.442→41.650ms. This is direct evidence of substantial
host/sequence variance. Candidate idle p99 worsens252.591→463.914ms; sampled
physics monitors also have adverse, repeated/lagged values. No causal speedup
or phone result follows. Sixty rendered samples cover unequal simulation
durations and actual turn counts. Richer retained QA dictionaries also prevent
attributing static-memory growth to a runtime leak.

Measured candidate gait cost remains explicit: near-idle240 poses/1920 solves
and0.775ms summed gait timer per rendered interval; near walk0.734ms,
mid0.312ms, fog1.003ms, remote0.636ms; far has zero bodies/poses/solves/rays.
The source-bound raw review contains all distributions, draw/primitive, audio,
memory and query costs. Final reviewed runtime and full-main results belong in
the handoff; scoped media/profile success never replaces combined acceptance.

Raw failed attempts remain evidence: initial step reach error, leaked temporary
test manager, accelerated teardown before native audio retirement, hidden-travel
reacquisition jump, parser errors, and one queued audio block at pause transition.
Corrections require a fresh run rather than relabeling an old result. No original
gate is weakened. Current accepted results, remaining tests, artifact hashes and
the exact frozen source are recorded in the status/handoff and Draft PR.

During the first corrected baseline profile, the assigned workspace began
returning `OSError30: Read-only file system` on writes. Existing files remained
readable; the completed source0b7f764 native/movie/audio evidence was preserved
in Library. A normal writable temporary directory allowed an independent exact
Git clone and detached baseline, copies of only our missing asset inputs,
verified private engine/driver and fresh imports for each checkout. No mount,
permission or shared checkout was changed. The interrupted profile is rejected;
the recovery receipt and original partial log are retained. Git remains durable
source storage; generated evidence is preserved in Library.

No main/player/world/character/layout/save/LAN/workflow/export/signing code or
Terrain branch is edited here. No paid service, additional external session,
automatic restart, background continuation or production release is performed.
