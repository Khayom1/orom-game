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

### Final navigation-source profile04

After the cleared-route correction, profile04 passes66 checks, with all31
reported source hashes matching published94b5f979. The baseline05 passes65 and
uses the same profile harness/15 authored fixture fields. Both use official
4.6.3 Mobile/Vulkan llvmpipe,1280×720 at0.85 scale,60 raw intervals/scenario,
no fixed FPS or MovieMaker. The profile is a1056-triangle focused pasture,
not the full village, physical phone or LAN transport.

| Scenario | Baseline p50/p95/p99 ms | Candidate04 p50/p95/p99 ms | Candidate gait ms/interval |
| --- | --- | --- | --- |
| Near rest |118.864/192.880/252.591|51.158/73.753/91.410|0.481|
| Near walk |153.435/243.953/435.042|60.774/116.607/281.900|0.892|
| Mid walk |108.581/197.164/280.666|36.129/58.189/110.119|0.312|
| Far logic |62.743/128.442/178.178|29.173/55.477/179.995|0|
| Near walk, fog |114.423/267.122/446.351|63.792/107.258/261.255|1.043|
| Remote near, local far |31.841/84.679/219.645|19.366/36.646/44.694|0.599|

These are observed host intervals, not attributable speedup or phoneFPS.
Byte-identical far images with zero physical goats still have very different
median timing, directly demonstrating confounding. Far p99 is slightly worse;
repeated/lagged physics-monitor far median0.702→5.602ms and fogp95
61.224→64.759ms also remain explicit. The60 observations span unequal simulated
time and route arrivals. Static memory includes retained QA dictionaries.

Actual runtime work remains bounded but nonzero: near rest240poses/1920solves;
near walk240/1525,mid80/524,fog240/1514,remote240/1446,farzero. Far has zero
physical bodies/gait/nav/audio work. Remote keeps ordinary authoritative gait
because another observer is near, while local-far audio is suppressed. Normal
navigation queries peak8/40; recorded maximum slice3558µs exceeds the2200µs
soft pre-query allowance, which is not a hard native-call bound. These windows
contain no active grid search, detour or cleared-route event; the separate
recovery RED/GREEN supplies that branch's proof. Pool4, peak2 voices and
unchanged textures/about0.1845MiB lower near GPU buffers are recorded.

### Incomplete rich capture04 and bounded evidence writing

The exact94b5f979 full-main recording printed98PASS/0FAIL and saved27 original
PNGs. Unlike03, all four goats reached actual refuge inside the unchanged80
frames and night recovery passed. Nevertheless, the process terminated during
final report serialization: the output JSON is0bytes, progress contains89 checks
at frame394, AVI is unfinalized and the launcher failed with247. No375-sample
final report or clean completion is inferred. Max-child RSS2,229,724KiB and
actual15:18:26–15:20:55 UTC execution are recorded; possible leadNight02 overlap
and shared host memory prevent attributing a cause from those observations.

The old writer built a second normalized dictionary/array tree and one complete
JSON string while the full main scene remained alive. The QA-only replacement
walks retained values directly with an8192-character text buffer, preserves
vector/nonfinite/key normalization, flushes to `.part`, and publishes by
same-directory rename. It checks failures and retains partial artifacts. This
removes an avoidable allocation peak, not a demonstratedOOM root cause.
Per-dictionary keys and the largest scalar still require memory; no fsync or
power-loss guarantee is claimed. Real retained375sample/27picture input is used
for native semantic round-trip verification, explicitly not to reconstruct a
successful gameplay result from partial captures.

The complete gameplay snapshot and all98 original assertions are retained.
Only the original six world-cleanup process frames move before serialization,
after actual mixer retirement. Two additional checks observe world retirement
and successful incremental evidence writes. Cleanup draws are separately
recorded and never added to the gameplay sample timeline. Final acceptance
requires the full report, matching completed progress, clean exit/marker and a
properly finalized movie with audio; a valid AVI header alone cannot pass.
The14 lightweight Python completion regressions pass; replay rejects incomplete
04 and completed-but-failed03, and accepts the existing valid profile04 contract.
Native writer03 subsequently passes all three parses and9/9 checks, with
364,888values/10,297,521bytes semantically verified. Intentional nonfinite oracle
warnings remain. Its four source hashes bind to published9128.

### Completed candidate05 — source9128

Actual16:17:01.175155–16:19:48.095844UTC,166.912s,exit0,unchanged360souter,
no timeout. Explicit Terrain terminal release and lead no-engine confirmation
preceded the granted16:17–16:24 interval. No host-wide exclusivity is inferred.
The preserved native warning reports685.0MiB disk space; no native/script/leak
errors occurred. Source and official engine stayed unchanged.

All100 checks pass. The first98 names/order and33 static original check calls
are unchanged; two additions require actual world retirement and successful
checkpoints. All52 incremental checkpoints succeed. The report preserves375
consecutive observations (frames20–394), all4IDs in every sample,27 original
images,11 stages and14 bounded waits. The original80-frame refuge function is
unchanged; four actual arrivals and dependent night recovery now pass.

Final JSON8,836,653bytes, SHA256
`12335066906782da0806afa7dadd35dd6dd67da71fbd3b4bf248410d9f693dfa`.
Completed progress matches that hash. Thirty report and5launcher source hashes
match both Git blobs and local files (32unique files). Properly finalized AVI
has402frames/26.8s and1,286,400stereo48kHz PCM frames, with matching footer;
SHA256 `7a51d66a1791c6160e6a39d9974cfe17fdb6e03683ee2fe175ecb58f3e389e10`.
Frame accounting is19setup +375gameplay +2audio-retirement +6cleanup =402.
Movie encoding15fps is not real-time or physical-device performance.

Actual main WeakRef retires over the original6cleanup frames, render395→401.
Static memory changes194,023,323→95,079,902bytes, a net observation. Writer
8,192character buffer/1,080stores/4.0549s completes atomically. Max childRSS
2,144,188KiB is not aggregate host/GPU memory or a demonstrated causal reduction
from the interrupted04 attempt. No OOM root cause is inferred.

The native soundtrack has2bleats,91hoofs and291advancing playback observations.
All91 hoof events match a same-goat supported stance marker in the same frame,
maximumXZ0.0002516544m. This does not replace exact callback-time/skinned-sole
proof. Master1,257,984frames,peak0.135822758,RMS0.012697223,zero discarded;
actual movie PCM1,286,400frames,RMS0.012556180,peak0.135803223,all finite.
Six playbacks/3Fauna actually retire; manager retirement is observed at504ms.

Whole-main contact audit includes5148supported/3903planted feet, maximum
plantedXZ3.483mm and target47.448mm. All27picture hashes match;25 are unchanged
from04 and both changed frames are directly reviewed. Picture-only bearing
samples cover416 finite hoof sets/416hits/6656authored vertices. Weak visible
weight, narrow-edge bearing, simplified anatomy and obscured bank-mouth views
remain explicit; no continuous natural-gait or subjective-listening approval.


### Native image and bearing limitations

The actual flat18 frame still looks lightly suspended. Same-frame authored
bearing rings resolve closest edges around-1.2 to+2.8mm from the native support
plane, while the highest points of those rings reach16–61mm. This supports
narrow edge contact, not four wholly airborne soles, broad flat bearing or
convincing weight. The diagnostic is16 authored bottom-ring points transformed
through the imported rig, with one local mask1 support plane per foot. It is
not a decoded render-skin readback or ground samples below every vertex.

Reentry also includes an instant with three lifted feet and one near-plane
edge; a still does not establish sustained flight or natural continuous gait.
Actual images remain necessary alongside contact gates. Smooth rounded bodies,
flat ears, bead-like eyes, faceted horns, heavy dark hooves and reduced pale-coat
distinction remain visible artistic limits. No shared-lighting change or
shadow-only explanation is claimed. The original native before/after portraits
are preserved independently; posed shape evidence is not new gait proof.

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
