## 2026-12-15 — source16 continuation, real FPS and durable recovery

Parent `5ca979591d8760753b10b6f8de190d0eee429306`, APK code16.
The existing rural world, swimming, NPC detours, finite objects, vehicle physics,
phone apps, LAN, source binding and signing identity are preserved. This source
adds30/60/120 selectable caps, an independent persistent render-FPS overlay and
an explicit owner-operated ordinary-game benchmark. It records actual monotonic
render intervals, separate menu time, tail/stutter statistics, normal audio/AI/
autosave and exact embedded source. Battery/thermal remain unavailable and no
physical A35 speed or display-presentation claim is made.

Actual ordinary-main validation found two product defects. Paused phone music
reported playing=false despite an allocated paused Vorbis playback, so the old
resume action restarted/replaced it; resume now reuses the same playback and
position. A single Escape opened Settings and then closed it again through the
newly visible panel's unhandled-key callback; the opening handler now consumes
that event. The actual three-cold-process settings/input regression passes21
checks, and the ordinary phone-idle/music gate passes17 with clean retirement.
The meter's39 native checks use explicitly synthetic clock fixtures for its
arithmetic and are not real-device performance measurements.

Actual Mobile GUI input now passes22 checks: FPS ON/OFF, all three caps,
350ms active stall, ordinary movement while recording, explicit partial Stop,
and automatic30-second recording. The complete segment contains152 real
render intervals over30.006124s,5.065633FPS,p50194.242ms,p95248.476ms and
p99285.615ms on Linux llvmpipe. Adaptive scale changes.79to.60 are disclosed;
this is not a fixed-resolution performance comparison or A35 measurement.
The meter separately retains the exact4Hz displayed window and a bounded
eight-entry actual slow-frame ring; latest per-frame samples may legitimately
differ. The deliberate stall retained a real598.160ms interval even after a
shorter290.863ms frame. All four original screenshots were opened: compact safe-position FPS4.5,
stall2.9, OFF absent, and saved-report panel. The final screenshot shows the
report heading, not its full scrollable metrics. Audio driver is Dummy; normal
audio services are enabled, which is not subjective listening evidence.

The player thumb target moves along the physical handset edge instead of
stretching the original skin. All eight matched before/after views were opened:
the sharp peak is reduced, contacts remain bounded, but coarse close-up palm/
forearm art remains. Settled pocketed phone poses no longer recompute invisible
hand/lens transforms; clock, saving, music and LAN keep running. Orchard color
LOD uses conservative transformed canopy bounds, both active cameras, stable
buckets and hysteresis while retaining every original tree/trunk/shadow. Water
skips distant-sky lighting only where its blend weight is zero, keeping angular
derivatives outside the branch. Final actual A/B acceptance remains mandatory.

The first A/B run failed its unchanged near-water/near-orchard pixel gates.
An unchanged-reference probe reproduced the water difference on dry sand too:
frames2–8 appeared stable, then incremental lighting changed again9–13. Capture
readiness now observes at least24 actual frames and12 consecutive identical
pixel observations, bounded60frames/90s per side. The one-LSB pair criterion,
original production sky, all geometry checks and60-frame ABBA sampler remain.
The initial orchard difference was not assumed fixed from this water result;
its full stable rerun subsequently passed44/44 with clean exit. All six water
pairs and the near orchard are byte-identical;18 actual PNGs and8 ABBA passes
were saved. Independent verification recomputed all timings and433 per-frame
convergence observations against saved pixels. The source23-file inventory
matches recovery529e922;26 evidence files were durably preserved as
OROM-source16-render-comparison.zip,15511110bytes,SHA256
298e2faa93c88c77092954bf6e2b38cbf4f5850588c746016e4178b1d9e94c9b.
Water local A7.83/7.57FPS versusB8.95/9.38 improved in this sample. Orchard
A5.008/5.004 versusB4.970/4.879 did not improve FPS despite8.50% fewer
primitives and two extra draws. Near protection adds21,924primitives at the
edge view. Keep this resource/quality tradeoff separate from a speedup claim.
The root opened the11 unique candidate/reference views; pixel-identical
counterparts were independently compared, not regenerated.

Source15 Actions49526134628 passed native gameplay gates but failed herd
teardown before APK export with six resources in use. Product capture now calls
the existing audio shutdown/retirement contract before scene deletion. An initial local
attempt retired three actual ambient streams without leaks but failed the
unchanged herd/terrain readiness check and remains rejected. The final local
capture passes4/4, including the unchanged35s readiness/four actual bodies,
three ambient playbacks retired, clean exit and547unchanged source/resource
hashes. Actual retirement took12291ms because one rendering frame outlasted
the soft1000ms between-frame check; it is not a hard1s wall deadline. The
exact-source full workflow must still replay native/render/Android gates.

The earlier executor replacement lost /tmp and /home/agent local evidence. All
19 isolated candidate files were recovered and saved at recovery commit
b7e03fcf9258b6e2ec2d1a891f46c4c5728de769; later edits continue from that preserved
work. A second49-file immutable snapshot is preserved at
529e922568c8ba131bc86a900ba99f38cc713bb1; every remote blob was byte-verified.
Official4.6.3, its pinned engine hash,94 original prepared assets and fresh
imports were independently restored. Raw CI15, the actual phone before/after,
local receipts and a deliberately partial70-second normal observer were saved
durably; their receipt names/limits are in RECOVERY_16.md. The older source15
local profile/raw20-minute soak packet was lost. Historical observed statistics
are not being presented as a retained final evidence packet.

The complete ordinary24-real-minute soak is a separate CI job with normal
soundscape/AI/autosave, immutable-source inventories,25 durable minute records
and bounded same-process OS/socket observations. Its heartbeat SHA, actual
last save/main-or-backup checksum, ordinary modes and full duration are checked
independently. No full-day PASS exists at this source preparation checkpoint.
Source16 local Python224/224 passed after the independent convergence, display
snapshot, Godot JSON numeric-schema and complete-day artifact verifier fixes.
Final exact-source platform results still must come from the new run.

LR-001–LR-013 are accepted from the separate current inbox, which is neither
edited nor merged. LR-010 was acknowledged explicitly; LR-011 andLR-012 have
dated fallback status in PR2. Main remains unchanged and PR2 stays Draft. This
checkpoint is not full artistic, auditory, A35, Android or unlimited-world
completion. RECOVERY_16.md and the OROM requirements ledger preserve concrete remaining
work rather than silently dropping it.

## 2026-12-15 — verify the observed profiling backend

Parent `14c6c8215d49e73c56b21c37a4ebb135e00f0c17`, APK code15.
Gameplay, graphics, physics, input, audio and networking runtime are unchanged.
The first matched0.4/current Mobile attempt completed both actual render runs
but the comparator rejected their literal setting names: old `DEFAULT` versus
explicit `GodotPhysics3D`. That rejected pair is retained unchanged and is not
retroactively marked accepted.

Independent native probes on the exact official4.6.3 executable showed the
same concrete Godot direct-space/body-state classes in both unchanged projects
and both real main scenes/player bodies. An explicit Jolt control returned
distinct Jolt classes. The generic PhysicsServer3D wrapper returned the same
name in all cases and is deliberately not identity proof. Versioned official
engine registration code corroborates the observed default selection.

The comparator and delivery verifier now require the pinned executable/version/
build, actual concrete space and body classes, non-threaded physics and matching
raw log/receipt observations. Raw setting names remain in the reports. Missing
or contradictory evidence, Jolt, generic classes and a different engine fail.
No sampler or baseline was modified. Python184/184, comparator13 and delivery50
passed before publication. Final source requires a new actual paired execution
and the full Android workflow; the rejected14 pair cannot substitute for it.

Inspection mode explicitly excludes persistence/autosave, ambient soundscape
and vehicle audio. The matched result is a rendering comparison, not complete
shipping CPU/audio cost. A separate ordinary offline24-real-minute main-scene
observation is prepared with isolated user data, unaccelerated time and normal
autosave; its outcome is still pending at this source checkpoint. No physical
A35, listening, battery or thermal acceptance is implied.

## 2026-12-15 — physical NPC recovery and guarded Android upgrades

Parent `bdcf3bfa4d929734fb8f9b6c13fb22777e8bbfcc`, APK code14,
LAN protocol10 unchanged. The existing world, player, phone, audio, swimming,
save, vehicle and LAN work is retained. The shared human controller now keeps
its original destination when a physical obstacle blocks the route. It brakes,
finds a supported local detour or waits and retries. Actual body motion queries
retain car/wall/prop collisions; requestable walking doors still open normally.
Household furniture reservations survive transient personal-space encounters.

Actual native31 checks passed, including the complete main-scene parked SUV,
low props, newly arriving player, fully blocked passage/removal, household
preemption and bounded concurrent searches. Retained crowd8/NPCswim27/
village35/rural41/beach16 and unchanged two-cycle delivery14 passed. The prior
delivery failure and rejected visual-test phase assertion are preserved. The
observer movie is a separate actual engine gate; its accepted source receipt,
four images and original mixed audio are required by final delivery validation.
See NPC_OBSTACLES_LR006.md for exact observations and soft timing limits.

Reviewing that movie found detached FP arms in the first shipping startup
frame. A cold main-scene trace reproduced the order: avatar evaluation saw a
zero camera offset before SpringArm placed it3.5m away. Initializing the actual
camera offset before enabling it fixes the cause. Native8 and actual Mobile9
passed, with root-inspected BEFORE/AFTER first frames and retained FP/TP input.
See PLAYER_STARTUP_05.md; warmed-up screenshot tests alone missed this defect.

The additional actual water-eye audit separated a coarse boundary geometry
error from a visibly mismatched clear-air haze colour. Corrected coarse edge
fans retain detailed/physical terrain. Fair-weather haze now matches the distant
ridge colours; rain, fog and night retain their earlier colour. Native haze8,
boundary11 and retained seam16 passed. The paired Mobile render passed18;
final combined-source CI must recapture it. COAST_HAZE_LR005.md distinguishes
the visible correction, unchanged pixels, extra geometry and worker timings.

The original official0.2 APK was downloaded and its real v2/v3 certificate
verified. It differs from the accepted0.5 development certificate, so an ordinary
in-place update from that APK is incompatible. The build now requires the
existing signing key and pins its public certificate before export and after
apksigner verification; it never silently generates a replacement. No production
key or private signing material was published. ANDROID_UPGRADE_05.md describes
the observed difference and an optional owner-controlled backup approach whose
physical restore is explicitly untested.

Delivery inspection now binds the native obstacle/coast source inventories,
real observer media and actual matched-profile output format to the selected
Git commit. Final local Python175/175, focused delivery48 and all five asset
manifest gates pass. The independent source-bound0.4/current comparison must run only
after this checkout is clean and all other local engine jobs have stopped.
Final Actions, independent artifact inspection, actual image review and final
delivery remain required. No physical A35 or subjective listening acceptance.
The recovered89b6485 workflow49512732095 completed successfully while this
checkpoint was prepared; its ARM64 APK/embedded source,13notices and Android
11/20/23 checks were independently inspected. It remains an intermediate source.
With that recovery run retained, feature-branch concurrency now favours the
newest source instead of spending another full run on an obsolete checkpoint;
main runs are never cancelled by this rule. Cancellation is not recorded as a
successful test and final acceptance still requires the entire newest run.
The fresh official inbox still contains LR-001 through LR-006; it is not edited
or merged. PR2 remains Draft and main is unchanged.

## 2026-12-15 — swimming controls and complete motion evidence

Parentfe3d99955bd091c4084191210f747eb1421e2999, APK code13. The inspected
native motion movie exposed a jump button that remained visible underwater
although jumping was unavailable. The HUD now follows actual swimming state:
jump/phone disappear in deep water, their stale owners retire, and movement/
look fingers survive. Returning physically to shore restores usable actions.
All previous20 controls/14 swim-object checks remain; extended gates26/18
pass, including a fresh actual airborne jump after continuous shore return.

The full product movie retains its previous24 assertions and adds14 actual
jump/wade/swim/turn/tread/first-person/shore and contextual HUD assertions.
The previous private-snapshot focused capture passed12 checks and produced
20.05s of real frames and engine mix; it predates the HUD correction and is
not represented as final-source APK evidence. Pale distant angular terrain
in that real capture is being investigated; no frame is edited or composited.

Portable source-bound baseline/current profiling and independently verifiable
delivery inspection/assembly are now repository tools. Focused delivery32 and
profile6 tests pass (full Python159 before the root HUD-only edit). Delivery
requires all final workflow gates, actual referenced media and source hashes,
unchanged source/artifact/run binding and the existing development certificate.
Its LR-006 contract intentionally fails closed until the pending NPC gate is
published. It cannot turn old15aa evidence into a new release or claim listening.

LR-006 and the newly diagnosed terrain defect remain isolated active work.
The authoritative inbox was freshly read again at this milestone; it still
contains LR-001 through LR-006. That branch is not merged or edited. Main stays
unchanged and PR2 remains Draft. Exact-source Android and final paired profiles
are pending; no physical A35 or subjective audio acceptance is claimed.

## 2026-12-15 — contextual audio and coastal material checkpoint

Parent89b6485d1ed5b9313c1d4e9964335bd3ea23105b, APK code12. The shared
swimming/measured grip/input ownership work is preserved. This checkpoint adds
actual Music routing for phone playback, isolated NPC speech capture, idle-first
finite effects voices and bounded physical-wall attenuation. Real mixer9,
full-main phone mixer14, retained Phone50/conversation6 with121clip decodes,
and all121 Python tests pass locally. New wall-clock mixer gates are required
in CI, and real mixed WAVs are retained as artifacts.

The coast-only material adjustment passes18 actual Mobile/Vulkan paired checks.
1398 protected low-coast/road pixels remain byte-identical; draws/primitives/
texture/buffer/video budgets match. Short software p50/p95 samples and their
CPU-image-retention qualification are in COAST_SURFACES_LR005.md. The visible
change is modest earth/olive colour and less uniform gravel, not rebuilt hills.

The parent quality2939 Actions49509366492 failed the unchanged second-day
rural delivery test: a walking resident blocked the unloading approach and the
pickup waited. First delivery passed; a diagnostic local rerun completed14/14
and identified bog_mavluda as the actual collider, confirming an intermittent
pedestrian/car stalemate. This failure is preserved. LR-006 is implementing
bounded physical detours and safe waiting across the shared human controller;
its unfinished runtime/QA are deliberately excluded from this checkpoint.

See AUDIO_QUALITY_LR005.md for actual causes and explicit auditory limits.
The video tool reports unsupported audio input, so pleasantness/listening is
not accepted from RMS or files. Goat/continuous-creek sound, natural distinct
Tajik voices and other remaining sound layers are not claimed as finished.
No physical A35 or new APK is inferred from these local results. The latest
fully accepted recovery Android remains15aa5d2/run49500119146. The exact new
source must pass its complete Actions pipeline and artifact verification.

## 2026-12-15 — shared swimming and measured hand contacts

Parent2939ff8c54bdc96bb9b9c80dbf74109ea9698d88, APK code11, wire protocol10
unchanged. This source integrates actual local-depth buoyant swimming, coherent
skin/capsule/head camera motion, coordinated strokes/treading and automatic
wade/shore transitions. It completes measured phone/stone palm orientation and
bounded five-digit contact against the actual weighted skin. Existing physical
parking, jump, lit footprints, world streaming, herd and all prior phone/LAN/
save systems remain present.

Fresh local gates: swimming35, full-main swim/phone/stone14, retained rural-water28, NPC swimming27, real
whole-scene ProductLAN61, hand24, held21, Product45 and resident prop18.
Actual main shoreline AFTER11 checks/24 frames were independently inspected.
[SWIMMING_LR004.md](SWIMMING_LR004.md), [NPC_SWIMMING_LR004.md](NPC_SWIMMING_LR004.md)
and [HELD_POSES_LR002.md](HELD_POSES_LR002.md) distinguish input-driven evidence,
initial failed fixtures and remaining art/Android limits. New required workflow
gates cover swimming, carried objects, NPC water and actual rendered entry/
turn/tread/exit. This checkpoint still requires its own full Android run.

The latest independently accepted recovery Android remains15aa5d2/run49500119146;
its exact APK and evidence are retained, not relabeled as this source.
LR-001 is acknowledged/complete; LR-002 and004 have new local corrections;
LR-003 remains locally verified; LR-005 and006 were separately acknowledged from
the latest owner inbox. Their bounded terrain/audio and real parked-car NPC
navigation work continues separately. In particular, an actual mixed-audio
movie was opened with the video tool, which explicitly omitted audio because
this model environment does not support audio input. Subjective listening is
pending; numerical audio checks cannot substitute for it. Keep reading the
separate live-requests branch after milestones and before final delivery.

## 2026-12-15 — live gameplay quality checkpoint

Parent2d3a7975eedab6211e6c18e5c08ae5f4d1ce36d2, APK code10. The recovered
15aa5d2 Actions49500119146 is now independently accepted, including v2/v3
signature, actual Android input/photo persistence and two native microphone
calls. Its evidence belongs only to that earlier source. The newer2d3a run
49504597962 was cancelled by a runner shutdown before platform acceptance.

Current source corrects same-pose phone grip/pocketing, cupped stone attachment,
physical low-speed tyre support, physics-timed jump and actual lit sole prints.
It integrates the already completed streamed bank vegetation. Focused native
groups pass: held poses21, jump15, footprint20, dynamics36, main parking9 and
banks24, with retained Product45/Phone50/Hand16/Interaction25/Movement23/
Character112/Climate15. Actual jump5, footprint14 and bank8 rendered checks
are accepted locally; phone AFTER art review remains tracked separately.
These are official4.6.3 native/software-renderer results, not A35 FPS.

[QUALITY_LIVE_REQUESTS.md](QUALITY_LIVE_REQUESTS.md) records causes, exact
evidence boundaries, rejected captures and the continuation order. LR-001 is
complete; LR-002 remains active; LR-003 is locally rendered/verified but awaits
this commit's platform run; LR-004 has an actual full-scene BEFORE reproduction
and remains in progress. Its unintegrated swim helpers are not presented as a
finished feature. Keep the owner's live-requests branch separate and re-read
it after publication. Do not abandon the earlier phone/world/LAN/save work.

## 2026-12-15 — persistent pasture and client clock correction

Parent: `d340b8b892c0c2df69d5bb55cdfdbe9a16d3ff86`, published water/streaming
checkpoint. This candidate uses APK code9 and LAN protocol10. Four original
CC0 goats now share one11834-triangle,15-bone skin; nearby bodies use actual
terrain collision, while stable needs/identity continue without distant physics.
Real drinking contact, a roofed storm refuge, local save/backup and host-owned
LAN snapshots are integrated. The existing v2 world save migrates the optional
herd field, and guests recover their own offline herd after disconnect.

Fresh final evidence on independently extracted Godot4.6.3 with the executable
hash unchanged before/after: fauna18, full-main18, two-process cold-save29,
session14, actual main-herd render3 and real two-process rural LAN228
(101host+127client). All180 retained LAN checks remain, plus48herd checks.
The full world packet was24.5KB raw / about4.8KB compressed, below the retained
48KB bound. The last replica observation error was0.0340m. No physical A35 or
two-phone acoustic/thermal result is inferred from these native runs.

The expanded real LAN test exposed an older client-clock bug: after receiving
the host snapshot, a slow local frame advanced the guest climate again. An
isolated production callback reproduction showed1.25s and2s erroneous additions.
Guests now evaluate received climate with zero extra advance; host/offline time
continues at the existing24-active-minute day. Ten focused checks and the
unchanged0.5s transport comparison pass. This is a concrete LR-002 broader-audit
fix; the entire request remains in progress until grips, drift and jump are
implemented and visibly verified.

The tracked sparrow output hash was stale relative to the independently verified
prepared937 artifact. Its raw source revision/hashes/license stay unchanged;
the recorded processed hash now matches that actual1830568-byte41-bone GLB.
Two new asset gates caught the original mismatch, then passed after correction.

A shared local Godot executable unexpectedly changed bytes and later failed to
start. That sample was rejected. Final fresh profiling uses private verified
copies; `tools/local_render.py` now checks the exact official binary hash before
and after every capture, and was tested against the actual corrupted file.
Accepted new0.4 coast comparison data preserves all230 tracked original blobs,
472prepared/import assets and the original HDR bytes. Final0.5 comparison and
exact-source Android acceptance remain separate pending steps.

LR-001 is complete; LR-002 is acknowledged and active. The owner inbox remains
separate at `live-requests/LIVE_REQUESTS.md` and must be read again after this
publication. No source from the inbox branch is merged.

## 2026-12-15 — recovered water, crossing and streaming checkpoint

Parent published source: `15aa5d200590c773afb73d49235f07c763a1eaeb`.
That parent fixes a specifically identified Pixel Launcher ANR obstructing
native Android input. Its helper only handles that launcher once; game ANRs,
unknown dialogs, unchanged input timeouts and runtime errors remain failures.
Its Actions run49500119146 was still running when this source was prepared.
The9374582 rural APK exported successfully but its Android input run failed;
neither that export nor earlier8b9c6b2 evidence accepts the newer source.

After the temporary executor was replaced, the published source and all missing
licensed assets were recovered from GitHub and digest-verified prepared937
assets. Unpublished changes were reconstructed and rerun in official
Godot4.6.3. Lost local captures/profiles are not represented as available files.

The new shared water field respects the actual elevated stream, original lake
and dry terrain. Its continuous bed passes below three independently collidable
bridges. Player wading, genuine skinned hand-contact events, rigid stone skips,
sinking, audio positions and six pooled rural impulses use that same surface.
The water mesh is clipped at the lake boundary and shares the lake wave phase;
361 samples show maximum2.96mm surface error and minimum0.41999m bed clearance.

Fresh clean native runs passed13layout,28water,14stone,14session-save,
23retained movement and25retained interaction checks. The complete main scene
also passed10continuous travel checks:1547.679m moved by actual vehicle inputs,
all three bridges crossed,99.913% four-tyre support, maximum0.09929m step,
0.8383m road error,153peak resident terrain cells and14physical cells.
Only the initial location is explicitly staged; there is no later relocation.
The retained terrain-stream suite passes43checks. Its walking fixture now adds
the three actual decks while walking, then removes them before the unchanged
heightmap tests; the same20cm support bound measures only2.712cm error. A separate
five-check full-product keyboard walk covers150.021m with1.327cm maximum support
error; all348 observations directly over the incised channel hit the actual
bridge body. Failed earlier fixture runs remain diagnostic history, not passes.

Actual Compatibility/OpenGL llvmpipe rendering passed7water checks and produced
three inspected full-scene PNGs. The elevated player stands at84.08148m below
84.5m water, a physical throw causes a skip/ripple, and the mouth no longer has
overlapping lake polygons. Six paired transition-render checks and16native HLOD
checks show the formerly open internal terrain boundaries closed while keeping
loaded foreground unchanged. These are software-renderer product inspections,
not physical Android frame-rate or audio-quality measurements.

Foliage construction is split into bounded samples, buffer filling and attachment
with cancellation/resource retirement. Its2ms work budget is explicitly soft;
all output, collision, LOD and96-cell capacity checks remain required.
Offline vehicle permissions are captured from their private session snapshot,
so cancelled Join and temporary Host permissions cannot rewrite saved loans.

The new water, stone, session, decor, HLOD and actual-render gates are required
in Android CI. APK version code8 is a new candidate; exact-source Android,
artifact verification and physical A35 acceptance are separate steps.

Live inbox: `live-requests/LIVE_REQUESTS.md`, read from the latest remote branch.
LR-001 was read and explicitly acknowledged in chat. Do not merge the inbox.
The small original farm herd is being finished separately; this checkpoint
does not claim its unfinished integration or reuse lost fauna test results.

## 2026-12-15 — rural world implementation checkpoint

Accepted recovery source: `8b9c6b2dd525649f27d14a4eff33bc956e1bf824`,
[successful run49483302613](https://github.com/Khayom1/orom-game/actions/runs/49483302613).
All four artifactZIPs passed independent digest/size/CRC verification; actual
ARM64 APK164591575bytes has SHA256
`05d8957d796ee68dd990c7e6d94ca2b64bfacce2e83a4d2a16467b436e04c534`.
Its embedded source and unchanged development certificate were checked.
Android x86_64:11input,20phone,23voice checks;2real permission-controlled calls,
37valid PCM packets, silent hangup and offline restart. Actual32.95s movie has
17gameplay checks, H264/AAC engine mix, no substituted soundtrack.44distinct
final workflow gate markers and no uncaught engine errors were found.
These accepted artifacts are a recovery point, not proof for this newer code.

This rural candidate adds a1536×2048m district,2.79km of connected graded roads,
Bogiston/Chashmasor,6new furnished homes/services,12new household people,
world streaming, treeLOD, actual bridge, live whole-world phone map/Companion,
a distinct finite-cargo pickup and actual owner driving/delivery. Atomic world
save and guest/offline restoration retain homes, relationships, cars and cargo.
Protocol9 preserves host authority and per-peer private bags/conversations.

Local actual evidence before publication: layout,43terrainstream,14content,
41population,32pickup,5pickup-audio,31driver,9loop,7grade,14delivery,
7carry,10continuous-travel,28fleet-policy,90full-fleet-LAN and21two-process
cold-save checks. Delivery uses two explicitly staged scheduled cycles, not
48minutes of continuous gameplay. Fullmain travel used1547.64m of real tyre-force
movement with one initial staged start only; all four tyres stayed supported,
both town loads and departure unload succeeded, and final safe exit passed.
The typed NPC reservation was corrected after actual ruralLAN exposed bool(String).
New ruralLAN and exact-source Android acceptance are recorded by their own CI.

Rendered review exposed foliage penetrating bakery walls and excessive distant
tree detail. Full canopy envelopes now clear rural interiors; shared geometric
LODs use25/75/190m ranges.48baked settlement meshes avoid the observed112ms
runtime construction spike. Use [OROM_05_RURAL.md](OROM_05_RURAL.md),
[OROM_REQUIREMENTS_LEDGER.md](OROM_REQUIREMENTS_LEDGER.md),
[RURAL_LIFE.md](RURAL_LIFE.md), [RURAL_DRIVER.md](RURAL_DRIVER.md) and
[WORLD_STREAM_05.md](WORLD_STREAM_05.md) for contracts and honest remaining work.

No physical Galaxy A35, two-phone acoustic call or production-signing validation
is claimed. DraftPR2 remains on feature/orom-sarband; main is unchanged.

## 2026-12-15 — crossing-crowd correction after the village CI gate

Candidate `7b2860ff58b34dbeb6827a6265e8a276e228acd1` failed run `49481592463` before Android export. The unchanged residents fixture found three original beach guests pinned at the central lodge approach; the accepted `324d56b` APK remains a separate preserved baseline.

Actual reproduction showed that a fixed side-turn could point towards an off-centre crossing body. `npc.gd` now projects inward motion away before passing, with bounded contact separation. No collision masks, speed, destination, assertion or timeout was relaxed. All six guests physically reach their assigned rooms in the original34-second rain window.

Local Godot4.6.3 verification: retained residents16 PASS using the CI invocation; new exact-jam physical gate8 PASS; village life35 PASS. The new gate resolves the three-person jam in737 physics ticks with maximum0.03498m movement/tick and minimum0.60081m capsule separation. Real doors open and close. Failed logs and trace remain preserved, and the focused gate is required in CI.

This correction's Android result must come from its own commit/run. The larger rural district is being developed separately and is not claimed by this checkpoint.

# OROM engineering checkpoint — 2026-12-14

**Latest continuation: 15 December 2026.** The earlier entries below are retained
history. The current extension is described in [VILLAGE_05.md](VILLAGE_05.md).
Its acceptance must come from its own source-bound CI; the independently verified
pre-village build below is a recovery checkpoint, not evidence for newer code.

## Preserved 0.5 Android baseline before village expansion

Exact source `324d56bb9d17e9da0e01b87d25198626b3cd4d09` completed
[run49476777677](https://github.com/Khayom1/orom-game/actions/runs/49476777677)
successfully. All four product/evidence artifact ZIP digests and CRCs were checked
against GitHub metadata. ARM64 APK:164516815bytes, SHA256
`1a2dd8c6cd52586adbc6c31ec55ea8095e2fa974ca1ff07dbb6465d8642b196b`.
Development certificate SHA256:
`f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162`.
It matches the earlier0.5development identity; no production key was created.

Native Android x86_64 passed11input,20phone and23voice assertions. Two calls used
the real Android input driver after the system permission dialog; first capture
pushed53760frames and delivered12PCMpackets, second capture pushed30720frames
and delivered24newpackets. Each hangup stopped input/transport; offline cold
restart kept both LAN and microphone closed. Very low virtual input amplitude
proves capture/transport/restart, not physical microphone/acoustic quality.
All raw Android and final workflow logs were inspected with zero uncaught runtime
errors. The actual25.35s movie retained the engine mix, and its profile explicitly
identified Linux Mesa llvmpipe. None of these FPS are Galaxy A35 measurements.

## Inland extension implementation checkpoint

After explicit owner authorization, a separate checkout adds a240×240mworld,
three furnished two-bedroom homes, teahouse, six household residents, ten doors
and two privately owned physical SUVs. Stable family/home/bed identity, real
collision routes, indoor weather shelter, bed-edge seated night rest, bounded
local memory and explicit vehicle lending are implemented. Protocol8 supports
all three cars/12seats and replicas of the new households/doors. Ordinary village
dialogue is host/offline; clients can request a validated vehicle loan.

The retained Product45, LAN73, ProductLAN51 and new fleet policy24/full-world90
checks passed locally. The new main-world13 checks include actual player movement
through the former boundary, terrain ray support, stable map identities, indoor
sound/camera/light integration and surf attenuation with distance. Household QA
also found and corrected furniture approach selection; a retained short-lived
climate scene exposed an awaited navigation-query lifetime leak, corrected with
incremental per-physics-frame construction and explicit disposal. Existing test
assertions and runtime-error gates remain required.

Actual architectural rendering exposed coplanar floor/terrain interference; an
original raised visual floor finish fixes it. Tables now have modeled tops and
legs. Near furnishings remain detailed while28m furniture and38m household-car
shadow ranges limit extra mobile work. Exact source/provenance, final render,
profile and Android results belong to the subsequent CI and PR acceptance record.
No photoreal final-art, autonomous NPC driving, lying sleep or physical A35
performance claim is made.

Base: `84eb4cea51818f897d47fd73f58ed560af9a02db`, PR #2, `feature/orom-sarband`.

## Movement root cause and correction

The saved game had a fixed Camera3D and mouse-emulated pointer rotation, no player body, joystick or collidable terrain. There was no Android movement path to repair. Added a feet-origin CharacterBody3D, acceleration, floor snap, slope handling, buffered jump, walk/run, shallow water movement and swimming state. Ground now has triangle collision. The spring arm protects the camera from world collision; viewpoint transitions are smoothed.

TouchControls owns distinct movement/camera/action finger IDs and ignores emulated mouse input. Release, cancellation, focus loss and resize reset input. Touch actions, keyboard and mouse all feed the same controller. Settings have been moved off the normal HUD. Tajik HUD context labels and menu text replace the English controls.

## Evidence at this checkpoint

`qa/movement_test.gd` dispatches actual InputEventScreenTouch, InputEventScreenDrag and InputEventKey events, waits for physics, and measures world-space position rather than changing controller variables directly. Godot 4.7.2 headless: 15/15 checks pass (body movement 1.78m, simultaneous look and movement, independent release, third-finger jump, stop, wall collision, walk/run, focus reset, both cameras, sit/stand and both slope directions). It writes `build/movement.json`. Main script also passes Godot parse checking.

This evidence is Linux engine physics, not Galaxy A35 performance or physical Android touch validation. APK rebuild, graphical review, licensed human character, contextual interaction, NPC and wildlife integration are in progress. Main remains unchanged.

## Continuation

Run `godot --headless --path . --script res://qa/movement_test.gd` then the full game smoke and rendered review. The existing official Poly Haven asset pipeline is preserved. Temporary local visual sources recovered from the previous APK are for local rendering only; CI still fetches and verifies the original sources.

## Playable world checkpoint — 0.2 candidate

Preserves both prior checkpoints (`e97c84e` real movement and `36c99fb` Android evidence/AVD repair). The original branch lacked a movable character; the assembled game now has a licensed, skinned Rocketbox player, two independently simulated human companions and seven rigged sparrows. Character source/animation conversion is pinned by SHA256; first-person arms share the full body's pose. No paid service or Codex/Work session was started.

Implemented typed context targeting with reach and obstruction checks, occupied-seat rejection, explicit confirmation and actual animation contact events. Sixteen persistent rigid stones can be picked up, carried, placed, thrown, skipped or sunk; release sweeps prevent teleporting through walls. Flattened convex pebble colliders fix the discovered downhill rolling of spherical stones. Player and NPC collision stay invisible. Seated body facing is independent of the orbit camera; chair pelvis offset and actual rock height were corrected after rendered inspection.

The 3D shoreline has terrain collision, scanned rocks, instanced grass/reeds, original organic trees/shrubs, recovering grass foot-trails, dynamic wind and local water impulses. Fixed excessive sky fog that had hidden the photographic background. This remains a finite playable shore with a photographed distant environment, not an explorable mountain world. Time is held at the authored morning; a full visual day/night/year simulation is deliberately not claimed.

Natural offline recordings now include public-domain lake waves and sparrow calls plus attributed CC BY 3.0 wind. Synthetic surface cues and original sparse music have independent buses and pooled spatial sources. Tajik dialogue has context and anti-repetition; human Tajik recorded voices are still missing. Available speech generation tools advertise credit spending and were not invoked under the zero-additional-cost instruction.

HUD is reduced to movement, look, jump/run, camera/settings and applicable contextual actions. Settings contain graphics, 30/60 cap, adaptive resolution, sound, accessibility and local diagnostics. True HUD-free photo mode restores via an actual double-tap event or Android Back. Runtime font coverage includes ғ ӣ қ ӯ ҳ ҷ.

### Verified locally

Official Godot 4.5.1 import and actual OpenGL compatibility rendering completed. The full scene executes real key input and physics; the visual path also picks up and throws the selected existing stone through input and the authored contact event, switches viewpoints, sits, and captures normal/photo/settings views. Actual captures were inspected; concrete problems were corrected rather than labelled success.

- Movement/input: 18 checks, including independent Android-style pointer ownership, real body displacement, slopes, jump, wall collision, cancellation and HUD recovery.
- Interaction: 24 checks, including obstruction introduced during an action, seat reservations, bird observation range, real release sweep, finite stone identity and water skips/sinking.
- Living world: 27 checks, including differentiated decisions, obstruction-aware vision, same-cell navigation clearance, stale gaze and direct-impact memory.
- Imported human runtime: 52 checks, including current-pose hand-contact events, grounded reach within the actual arm span, and safe action-completion callbacks.
- Python asset/package regressions: 22 checks.

Evidence lives in CI artifacts under `build/*.json`, `build/*.log`, `build/*.png`; local renderer output is **not** Galaxy A35 performance. Local world textures were recovered/re-encoded from the previous APK, so they are not original-source quality/provenance. CI downloads and verifies original licensed sources. New ARM64 export, signature verification, Vulkan rendering and native Android MotionEvent/lifecycle tests are required for this commit; they are not marked complete here before the run.

### Remaining acceptance work

Recorded original Tajik human voices; dedicated swimming motion; extended world/time/weather art; physical Galaxy A35 multi-touch, sustained FPS/frame pacing, Android process PSS, battery and thermal checks. Local diagnostics report Godot memory and rendering counters, not total process RAM or measured GPU execution time. Deliver only the signed ARM64 artifact and identify the separate x86_64 APK as emulator validation.


## Follow-up: reproducible audio and precise seating

Actions run `49371156984` for `dbf28e1` prepared all three humans and the sparrow successfully, then stopped on Wikimedia HTTP 429 while fetching nature audio. No APK is attributed to that failed run. Preserve the five already verified, licensed OGG outputs directly in Git (2,167,752 bytes total); normal builds now validate their hashes and provenance without network access. Explicit `--rebuild` retains the source transformation pipeline with bounded Retry-After handling. Eight new tests decode actual Vorbis files and reject malformed/missing files or changed provenance. The generated-asset cache excludes the committed recordings and their manifest.

Conversation context now respects the real listening cooldown. NPCs reach a seat through a collision-checked final approach instead of playing a seated pose up to 0.28 m away. A clear seat measured 0.0 m final horizontal error; a thin obstruction kept the NPC 3.35 cm away and standing. Player seat support is independent of the scanned rock's scale; the production collider regression measures 0.0 m seated drift. Full-body/FP arms switch at actual camera distance during the zoom.

Current verified headless counts: 18 movement, 25 interaction, 31 living-world, 52 character checks; Python asset/package/audio checks: 30. All are engineering evidence, not physical phone performance. New Actions run still required for the updated head.

## Android startup evidence correction

Actions run `49372534875` for `e45a35b` passed all 30 Python tests, 126 Godot checks, the integrated smoke test and actual Mobile/Vulkan rendering. It exported and verified a signed ARM64 APK with no INTERNET permission, then installed the separate x86_64 validation APK and cold-started Godot on Android 15. It did **not** complete native input verification: the harness took its first screenshot while Android's first-use immersive-mode confirmation still covered the surface. The purported telemetry file contained `cat: files/diagnostics.json: No such file or directory`, not game telemetry. An `adb exec-out` exit status and a nonuniform screenshot were therefore insufficient readiness checks.

The follow-up waits for valid structured diagnostics and advancing physics frames before collecting gameplay evidence, dismisses the system onboarding overlay, and preserves the existing native MotionEvent and lifecycle assertions. Real movement/look pointers remain held until the host observes both; jump-count advancement and three simultaneous touch owners are now required as well. Diagnostic exports write a complete temporary file, flush and close it, then rename it atomically; the settings menu only reports a successful save after the operation succeeds. A local Godot 4.5.1 execution of the actual `--android-test` path produced valid JSON without runtime errors. All 36 Python tests pass, including regression cases for shell errors, stale telemetry and injected-but-unobserved jumps. A new Android run is still required before declaring its input and lifecycle gates passed.

Actual rendered inspection also exposed undersampled stripes in water reflections. The shader now filters wave normals by screen-space derivatives and samples panorama mip levels using the reflected UV footprint, including the longitude wrap. Low-frequency phase warping reduces rigid wave periodicity. The same two reflection texture samples are retained; inactive local impulses skip work. A full Godot 4.5.1 GL gameplay render compiled cleanly and passed `OROM_SMOKE_OK`; inspected shore captures showed cleaner water while retaining broad waves. This is image-quality verification, not a measured phone-performance improvement.

## Preserve successful preparation across SDK failures

Actions run `49375583201` for `b4ba54e` passed all 36 Python tests, 126 Godot checks, Mobile/Vulkan gameplay rendering, signed ARM64 export, the separate x86_64 APK export and the native Java touch-driver compilation. Its Android stage failed while sdkmanager downloaded a newer emulator (`Error on ZipFile unknown archive`), before boot or application launch. It gives no new native input measurements. The inspected Vulkan capture confirms the water reflection correction on the production rendering path.

The follow-up reuses a verified, executable emulator already present in the hosted SDK and only installs missing Android components, with bounded retry and post-install verification. Asset caching is now explicitly saved after its regression checks, so a later platform setup failure cannot discard successful licensed-source preparation. Four focused SDK fixtures cover reuse, recovery from corrupt downloads, rejection of false installer success and installation of only the missing image; the full Python suite now passes 40 tests. No gameplay assertion is removed or relaxed. A complete native Android run remains required.

## Android Emulator Swappy presentation issue

Run `49377254126` for `dc69387` passed all preparation, cache preservation, 40 Python tests, 126 engine checks, Vulkan rendering and both APK exports. The guest booted and installed the game, but its log showed Swappy initialization followed by repeated `QueuePresentKHR failed with error: 5`. No gameplay telemetry appeared within the 180-second deadline; native input was not exercised.

This matches the upstream [Android Emulator frame-pacing issue](https://github.com/godotengine/godot/issues/121035) and its [merged fix](https://github.com/godotengine/godot/pull/121701): gfxstream returns a different queue handle on repeated lookup, so Swappy cannot match the presentation queue. The follow-up disables `display/window/frame_pacing/android/enable_frame_pacing` only while exporting the separate x86_64 validation APK. The production project and presets are restored even when export fails; the previously exported ARM64 APK retains normal frame pacing. Mobile/Vulkan remains selected for both.

Debug-only startup markers now identify the actual app data directory and successful scene initialization. Atomic diagnostic snapshots expose the effective frame-pacing setting, and native verification requires the emulator override to be observed in every sample in addition to all ten gameplay/lifecycle assertions. Presentation errors also explicitly fail the final native log gate. Local full-scene smoke execution passed cleanly; all 41 Python tests passed. The override still requires an actual emulator run before it can be called successful. This configuration difference must accompany any Android test evidence and cannot establish physical Galaxy A35 frame pacing or performance.

## Observed native gameplay and corrected lifecycle baseline

Run `49379939414` for `0862211` reached actual Android Mobile/Vulkan gameplay without the prior presentation error. Runtime markers confirmed the expected private files directory and the emulator-only frame-pacing override. Native MotionEvents moved the character 0.40397658 m, changed camera yaw by 0.4536 radians, recorded independent movement/look owners 0/1, incremented the physical jump count from 0 to 1, and recorded three simultaneous touches. Released and resumed owners were both -1. Real Android screenshots and a 24-second screen recording are in that run's evidence.

Nine of ten behavior checks passed. The sole failure compared the airborne movement sample at y=1.3896457 with the landed return at y=0.8308514. The x/z coordinates were exactly identical. The 0.55879426 m difference was expected jump landing, not observed horizontal drift, so that run is not described as a complete pass.

The follow-up preserves that original movement/jump sample and obtains a fresh grounded sample with released pointers immediately before HOME. Resume is compared against this actual lifecycle baseline, retaining the 0.5 m limit and all original behavior requirements. A new explicit baseline gate makes eleven behavior checks; frame-pacing validation covers all six samples. Regression fixtures reproduce the real airborne/landed coordinates, reject actual 0.6 m post-baseline drift, and reject airborne/stale/held-pointer baselines. All 44 Python tests pass locally. The next native run must validate the complete sequence before final delivery.

## Complete native pass and truthful foreground frame timing

Run [49381912621](https://github.com/Khayom1/orom-game/actions/runs/49381912621) for `9e51a98f1ebf7c64b2e16e378efcea88aeb2ec7e` completed successfully: 44 Python tests, 126 Godot checks, the integrated smoke test, actual Mobile/Vulkan captures, signed ARM64 export and all eleven native Android behavior checks. Android MotionEvents produced 0.4042743523 m horizontal displacement, 0.4536 radians of camera yaw, a physical jump count of 0 → 1 and three simultaneous touch owners. The grounded pre-HOME and resumed positions were identical (0.0 m drift), owners cleared, and physics advanced from frame 192 to 224. The emulator-only frame-pacing override was observed in all six samples. This is Android 15 x86_64/SwiftShader evidence, not a Galaxy A35 performance test.

Final evidence review found a separate profiling defect: `_process(delta)` is simulation time and can be capped by Godot's physics catch-up limit. The old `frame_p95_ms` values could understate real slow-frame intervals, so previous p95 results must not be used as wall-time measurements. Foreground frame intervals, diagnostic export cadence and adaptive-quality cadence now use monotonic `Time.get_ticks_usec()` intervals. Pause/focus loss and resume/focus return reset the sample window; foreground stalls remain measurable. Reports include `frame_sample_count` and `frame_timing_source=monotonic_process_interval`. This remains main-loop timing, not GPU duration or display presentation timing.

The focused production-scene regression records an intentional 850 ms stall without truncation, verifies pause/resume exclusion and checks the next interval against the real monotonic clock. All five checks pass in Godot 4.5.1 with a clean exit; all 45 Python tests pass locally. To keep native input verification independent of faster telemetry, the host acknowledges held movement/look pointers only after an actual 0.50 m horizontal displacement from the baseline; the existing final movement, third-touch jump and lifecycle gates remain intact. The new exact commit still requires its own complete Android build and input run before its APK is delivered.


## 0.5 recovery checkpoint — 2026-12-15

Live branch and Draft PR #2 were independently read at `200f89d7a3a46e84c674d93ce3d2e8aedd45a401`. No newer Actions run than `49384814653` (0.2 / fd678a1) was present. The Android workflow is enabled, but only main pushes and pull-request events were configured; the absence of a 0.4 synchronize run has not been conclusively explained. Explicit `feature/orom-sarband` push builds now give a direct build path. Skipped duplicate first-party PR jobs retain a separate concurrency group and cannot cancel the branch build.

The previously omitted resident and voice runtime gates are now included. A cached **development-only** debug signing identity is excluded from Git and artifacts. It is not a production key. The first build does not share the discarded 0.2 identity; cache eviction can still require a clean install. A protected durable release signing identity remains a separate owner task.

Before gameplay changes, the original pinned Poly Haven visual pipeline, seven Rocketbox character conversions and generated foley completed locally; the baseline Python suite passed 50 tests. These are asset/pipeline checks, not proof of the new APK. Android and physical A35 verification remain separate. New vehicle, handset, controls and LAN work is in progress and is not claimed by this infrastructure checkpoint.

## OROM 0.5 integrated product checkpoint — 2026-12-15

Recovered from real remote0.4 head200f89d; infrastructure checkpoint9422efc is the parent. New native code connects the physical4x4, three-mode camera/handset, actual-media apps and LAN service to the existing scene. The current main-scene integration passes27 functional checks without engine errors; contextual hold/multitouch tests pass20. The rendered phone takes real JPEG/AVI and gallery plays recorded frames. Vehicle and LAN independent physics/socket results are documented in their module records. New original art/audio binaries, hashes, licenses and generators are committed together.

The first restored Android run49456145605 failed at the old resident90-second timeout, not a resident assertion; the required scenario itself lasts89.6 seconds before startup overhead. The budget is now150seconds, all16 assertions unchanged and locally passing. Android acceptance of0.5 remains pending the actual workflow. No0.2 artifact is relabeled. Phone hand-grip visual refinement and full-world two-instance LAN testing continue in the following checkpoint; see docs/OROM_05.md for explicit remaining work. Draft PR2 remains the review surface; main is unchanged.

## OROM 0.5 ownership and platform validation checkpoint — 2026-12-15

Run49457953753 on ab4b889 passed asset/Python/import and all preceding gameplay gates, then correctly failed its strict phone-test log gate after49 successful assertions because4 Vorbis resources survived shutdown. The phone now unpauses/stops old playback before replacement and shutdown; the isolated test waits for actual weak-reference retirement within1second. Three consecutive native4.5.1 runs now exit0 with49PASS and no leak/error text. The gate remains strict.

Two complete production main scenes now pass51 shared-world tests over real ENet. This exposed and fixed a true physics problem: interpolated remote character capsules could launch the authoritative car at entry/release. Proxy collision exceptions persist outside seat ownership, and suspension support rays cannot rest on people. Vehicle runtime now has41 checks, including these regressions. LAN state uses bounded Zstd with a48KB decompression ceiling and protocol6; the typical common snapshot measured767bytes instead of1876bytes. Service tests pass49 unit and72 three-process assertions.

Six residents now hold actual phone/fishing props with hand targets, visible fishing line/float, swimmer-space retraction and culling. The resident activity module passes18 runtime checks without an extra viewport. Phone focus/hand pose was visually refined; optional original music remains off at cold start. Main no longer loads obsolete panorama4K/8K textures that the new ridge renderer never samples.

The Android harness now projects the real3D phone screen to read-only diagnostics, then uses Android MotionEvents to open apps, capture a real JPEG, view it and verify persistence after native app restart. This is implemented and locally source-validated; actual Android execution remains pending the new workflow. Shared loose-object/bird replication is the next isolated change and is not included in this checkpoint.


## OROM 0.5 shared-object and visual QA checkpoint — 2026-12-15

Continues f47931fdfd0d3d0985610c389152b54395a0aa08. SharedObjects now passes86 real
two-world ENet assertions. Stones remain finite and host-authoritative, pickups
require exclusive claims plus actual handcontact, and release/disconnect/timeout
return the same body to physics. Seven birds and water impacts follow the host.
The new10760-byte snapshot compresses to2409bytes and uses reliable fragmentation
under the48KB limit. Protocol7 rejects older peers; snapshot construction is10Hz.
The small continuous driver-command stream has its own ENet channel;73 real
three-process service checks and49 unit checks pass on the new protocol.

Actual rendering revealed a thumb-through-screen defect. Full-player grip is
corrected with inward palm and thumb opposition, and16 actual-skeleton assertions
now cover this failure. Resident props retain18 passing checks. The native
MovieMaker sequence and its encoder preserve actual engine frames and audio;
20FPS denotes encoding cadence, not A35 performance. See VALIDATION_05.md for
provenance, reproduction and the separation of Linux, Androidx86_64 and ARM64.

The final platform outcome belongs to the exact-head Actions run and its
SOURCE_COMMIT/signature/ABI/hash artifacts. Do not infer that outcome from earlier
local test counts or0.2APK evidence. Remaining hardware acceptance, natural
voice replacement, production signing and art/animation refinement stay explicit.


### Verified Android milestone

f47931f / Actions49459030686 is fully green: all asset/gameplay/render gates,
ARM64 export/signature/source/ABI/licenses/permissions, x86_64 native Android
input/lifecycle, and actual phone photo/gallery persistence passed. The first
verified0.5ARM64 APK is164655898bytes with SHA256
418e28ff27e825f9df148d85b05015222ed0836f83464b1ac7d5f7eed6eca6bb.
This is preserved as a real checkpoint, not relabelled with later source.
The moving-cabin follow-up fixes52.5cm of camera lag, adds a28th integration
assertion, and the staged native movie passes13 transitions with original mix.
Finalcode/evidence must be rebuilt together after those changes.


### Actual occupant alignment follow-up

Native rendering and bone-space measurements exposed a0.50m authored seated-root
offset and~0.41m missing wheel reach. Vehicle-only visual compensation now aligns
the pelvis/cushion and full/FP wrists for local and remote occupants, and resets
outside the vehicle. Actual integrated checks grow to36; original41vehicle
physics checks remain passing. Camera eye/collision/seat anchors are preserved.

### Native Android call-harness correction

595b5bd / Actions49462373786 passed strict native gameplay/shared-object/render
gates and produced a verified ARM64 APK. Separate native Android input/lifecycle
and 19 phone/photo/persistence checks passed. The new call harness failed before
Join after 1.618 seconds because it required the legacy global `mobile_data`
setting to be exactly `0`; that raw setting was not recorded. No native
microphone permission or PCM capture was attempted, and final movie/profile
steps were skipped. This is a failed complete run, not a final delivery PASS.
The narrowly scoped follow-up records actual radio/connectivity evidence and
retains the offline/airplane requirements before retrying the full workflow.

Actual Android screenshot inspection also exposed first-frame view timing.
The follow-up validates camera preview pixels only after observed render frames,
and defers Phone Focus until the real evaluated hand grip clears the glass.
On-foot, driver, passenger and cancellation checks bring Product to 45; hand
contact remains 16/16. The first displayed Focus frame was inspected in a real
local render. Native Android outcomes still require the new exact-source run.

### Observed slow-render Focus harness failure

6bfa0d3 / Actions49465445235 passed 80 Python cases, strict native gameplay,
shared-world tests, Vulkan renders and signed ARM64/x86_64 exports. Android
input/lifecycle also passed. The phone helper failed when its third real camera
tap cancelled the pending Focus requested by the second tap. Each tap advanced
only one actual rendered frame in the roughly 1 FPS software emulator. A native
1 FPS replay reproduced the failure and then entered Focus correctly when the
pending hand/contact transition was allowed to finish. The correction observes
pending/hold/contact/pose state and waits before another tap; it does not relax
the visual grip condition or remove user cancellation. Voice/movie/profile were
not executed in this failed run. Its intermediate ARM64 artifact must not be
relabeled as a final successful delivery.

The local follow-up passes all 86 Python cases, including six asynchronous Focus
helper regressions. It also fixes the independently reproduced permission-pause
loss of microphone intent and preserves queued PCM after a slow frame. Required
service lifecycle and native-mixer gates pass 24 and 5 checks respectively;
the former uses a declared input spy, the latter a declared synthetic oscillator.
Neither is presented as native Android microphone or acoustic verification.
Existing 49 LAN unit and 73 three-process checks remain passing. The exact next
commit must run the complete native Android, movie and profiling workflow.

### ce1cf9a: green workflow was not sufficient for acceptance

Actions49467907708 finished successfully on ce1cf9a. Actual Android input and
20 phone/preview/photo/persistence checks passed. Call signaling, the native
permission dialog, hangup and offline restart also executed, but capture was
reported unavailable with zero PCM. Raw log inspection found three `E godot`
errors: resume/focus tried to add the microphone child during notification
traversal, then tried playback outside the tree. The old log gate only rejected
SCRIPT ERROR and the helper accepted a generic start-failure string. This is a
reproduced application defect, not established emulator unavailability; this
otherwise green checkpoint is not the accepted final delivery. A safe deferred
start, propagated-notification regressions and strict Android runtime-error
classification are required in the next checkpoint. Keep this evidence boundary
even after a later build passes.

### Native microphone restart correction and engine migration

The native 4.5.1 OpenSL implementation retains stopped recorder handles, and its
Android permission callback starts input outside AudioServer ownership. The
current workflow now pins official Godot4.6.3 engine/templates with checksum
verification, keeps GodotPhysics3D explicit, and uses Android Build-Tools35.0.1.
Full clean asset import succeeds. Existing4.5.1 results remain historical;
current platform evidence must be regenerated from the same new commit.

The grant handler immediately retires/adopts/closes the native input opened by
JNI, then uses the deferred consent/call/permission/foreground gate. Failed
starts clear ownership; late grants after hangup or disconnect cannot reopen
capture or forward PCM. Thirty-nine native lifecycle assertions pass, including
actual propagated notification traversal and declared external-driver spy cases.
Android now retains its full voice-phase log and rejects runtime errors before
classifying capture. Actual native frames and new received PCM are required for
both an initial call and the next call after hangup. Dummy-only unavailability
is distinguished from a real driver failure; acoustic and physical A35 testing
remain separate hardware acceptance work.

Clean-import4.6.3 validation now passes all23 required native gate groups and102
Python cases. Complete-world LAN51 and SharedObjects86 still pass, with real
process exits and no runtime errors. The observed executable
4.6.3.stable.official.7d41c59c4 retained SHA256
f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3
before/after the full batch. Actual Android input, camera/media, two native call
cycles, final movie and profile remain required on the subsequent exact commit.

### Selfie grip remains valid after Focus entry

The real phone capture exposed a pre-existing 12cm handset shift on front-lens
selection. It exceeded arm reach and put the palm through the screen after
Focus's initial contact guard. The handset now keeps the reachable rear-lens
pose; only front-camera aim/FOV handles selfie framing. Actual wrist error is
about0.12mm instead of16mm, and a new post-video/aiming lens-switch check verifies
contact, clear fingers and no handset jump. Actual phone-render10, Phone49,
Hand16 and Product45 pass; the workflow now also runs this render on Vulkan.
Checkpoint05505b6 preserves the independently validated engine/audio migration.
The selfie follow-up requires the complete exact-source Android/movie/profile run.


### Android QA launch after the Godot 4.6.3 security change

Run 49473940514 for candidate 2a2a726 passed the native gameplay, actual
Mobile/Vulkan scene/phone gates and signed ARM64 export. Android acceptance
failed before input, phone or calls: the raw app log shows the engine/main scene
starting with launch parameters [] and OROM_ANDROID_START test_mode:false.
The 180-second diagnostic deadline therefore could not pass. Emulator Qsri
fence warnings are not established as the cause of this failure. Movie/profile
stages were correctly skipped; this run is not a final accepted delivery.

Official GodotActivity.kt at 4.6.3-stable (Git blob
e2fc0c5426ac5050ee44d6e562cc0cd51f71bd2f) deliberately removes
command_line_params extras sent to an exported activity or launcher alias. It
separately reads trusted arguments from the packaged assets/_cl_. The supported
Android exporter command_line/extra_args option now embeds '-- --android-test'
only while creating the disposable x86_64 QA APK. The ARM64 delivery is exported
first without this argument, and the original project/preset files are restored.
No activity protection, renderer or production setting is weakened.

check_apk.py now decodes the real little-endian argument file, rejects missing,
truncated, malformed, misordered or duplicate QA arguments, requires the exact
user argument for the explicit x86_64 QA export and forbids it in the delivered
APK. All three cold-start/restart helpers use a normal Activity launch. The
exporter may append engine flags after extra_args, so actual landscape/fullscreen
and input checks remain required; intent extras are not used as a fallback.

107 Python regressions, shell syntax, YAML/export-transform verification and
inspection of the actual previous ARM64 APK's absent QA argument passed. The
same 180-second startup deadline, all native input/media tests, two real native
microphone calls, post-hangup silence, full runtime-error rejection and offline
restart remain mandatory for the corrected source's subsequent full CI run.
No Android capture or final APK acceptance is claimed by this checkpoint.

Primary source:
https://github.com/godotengine/godot/blob/4.6.3-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/GodotActivity.kt
https://github.com/godotengine/godot/blob/4.6.3-stable/platform/android/export/export_plugin.cpp


### Live request recovery communication

LR-013 was freshly read and acknowledged2026-12-15T12:47:58Z in main chat
and PR2. No genuine engineering blocker or required owner action existed at
that time. Local execution and pendingCI/full-day/Android acceptance were
explicitly distinguished. LR-012 durable recovery continues without hidden
processes, redundant jobs or any inbox mutation/merge.
