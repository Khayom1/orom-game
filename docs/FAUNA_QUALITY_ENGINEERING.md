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
before holding still. Existing visibility, shadow and animation-distance limits
remain in place; hidden animals add no gait support queries.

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
  --only fauna,world,motion,behavior,lifecycle,audio --label native_attempt_01
python3 tools/fauna_quality_verify.py --godot /absolute/godot-4.6.3 \
  --only cold-save,session-save,lan --label persistence_attempt_01
```

The deterministic motion/behavior/lifecycle fixtures use accelerated fixed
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
The optional 15-fps movie is an encoding choice, never performance evidence.

The separate profile refuses MovieMaker/fixed-FPS. It measures monotonic rendered
frame intervals on the same focused four-goat Layout patch, with matched camera,
lighting, routes and LOD distances. It reports raw intervals, process/physics
monitors, primitives/draw calls, memory and measured AI/gait/audio counters.
Different controller arrivals are disclosed. Performance primitives include
passes and are not unique asset triangles. Software Mobile/Vulkan results on
llvmpipe describe this host; they establish neither causal device speedup nor
Samsung A35 acceptance. Final whole-world Android, signing/ABI and soak gates
remain unchanged and belong to the integration lead.

## Failure preservation and current scope

Raw failed attempts remain evidence: initial step reach error, leaked temporary
test manager, accelerated teardown before native audio retirement, hidden-travel
reacquisition jump, parser errors, and one queued audio block at pause transition.
Corrections require a fresh run rather than relabeling an old result. No original
gate is weakened. Current accepted results, remaining tests, artifact hashes and
the exact frozen source are recorded in the status/handoff and Draft PR.

No main/player/world/character/layout/save/LAN/workflow/export/signing code or
Terrain branch is edited here. No paid service, additional external session,
automatic restart, background continuation or production release is performed.
