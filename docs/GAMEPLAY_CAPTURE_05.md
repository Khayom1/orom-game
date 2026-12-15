# Native gameplay movie · OROM 0.5

`qa/product_capture.gd` records the actual playable scene using Godot MovieMaker.
It drives the shipped input paths: dynamic touch joystick, a second look finger,
HUD phone/camera actions, touch projected onto the physical handset, the Camera
shutter, Gallery, Maps, long/short door actions, keyboard throttle/brake, interior
camera, lamps, horn and safe vehicle exit. Each important transition is checked
at runtime. It does not display prerecorded gameplay or substitute prepared
images for an in-game photograph.

The later motion-quality section begins with a labelled cut to dry supported
shore. It then uses the actual jump HUD, forward input and look/camera inputs
for a jump and landing, shallow wading, automatic swimming entry, a deep-water
stroke, a turn, stationary treading, a First Person water view and a complete
return to dry land. There are no position, velocity or pose rewrites after that
segment's initial placement. Every intermediate frame is rendered into the
movie; none of the swimming distance is skipped with a hidden simulation jump.
The earlier phone, car, village, rural-map and herd stages/checks remain present.

The opening, car, water-route, village and herd placements are deliberately
arranged QA cuts and are labelled in-frame. Other input, character motion, NPCs and vehicle physics
continue normally. Morning lighting is held fixed to prevent slow software-render
wall time from advancing weather faster than the MovieMaker timeline. The
separate clock/weather tests remain authoritative for the active-time ratio.

The movie enables the real scene audio manager and vehicle sources. Godot records
its own master mix. `tools/encode_product_video.py` retains that audio while
encoding H.264/AAC MP4, decodes the resulting audio to measure RMS/peak and checks
that it contains non-silent samples. No external soundtrack, generated frame,
frame interpolation or source-OGG splice is used. The separate in-phone video
recorder still has its explicitly documented silent MJPEG limitation; this
external native-engine QA recording does not change that capability.

## Reproduce

After the standard asset preparation/import gates, a local software-rendered run
uses the exact Godot 4.6.3 binary:

```sh
OROM_GODOT=/absolute/path/to/Godot_v4.6.3-stable_linux.x86_64 \
OROM_RENDER_METHOD=mobile \
OROM_RENDER_TIMEOUT=600 \
python3 tools/local_render.py --script qa/product_capture.gd \
  --write-movie build/gameplay.avi --fixed-fps 20 --disable-vsync
python3 tools/encode_product_video.py
```

CI can instead use its existing `xvfb-run` renderer:

```sh
timeout 600 xvfb-run -a godot --path . --rendering-method mobile \
  --audio-driver Dummy --resolution 1280x720 --disable-vsync \
  --script qa/product_capture.gd --write-movie build/gameplay.avi --fixed-fps 20
python3 tools/encode_product_video.py --source-commit "$(git rev-parse HEAD)"
```

The SHA argument must be the verified checkout that actually produced the movie.
Local worktree captures deliberately do not invent a clean source-commit claim.
The final CI build supplies matching source provenance for the APK and evidence.

Outputs are `build/OROM-0.5-gameplay.mp4`, `build/gameplay.json`,
`build/gameplay-media.json` and selected `build/gameplay-*.png` native frames.
The JSON includes transition checks, stage times, sampled vehicle positions and
speed, the new per-frame water/jump observations and actual contact-event times.
The encoded-media report adds stream properties, PCM measurements and both movie
hashes. Contact events identify where the shipped mixer should play; they do not
substitute for listening to the movie's actual audio.

### Focused motion and audio validation

Before spending time on the complete product movie, the same script can run only
the newly added motion section. This is separate QA evidence, not the complete
delivery clip. It saves `build/gameplay-quality.json` and its own movie filename,
so a focused run does not overwrite the full movie's transition report:

```sh
OROM_GODOT=/absolute/path/to/Godot_v4.6.3-stable_linux.x86_64 \
OROM_RENDER_METHOD=mobile OROM_RENDER_TIMEOUT=600 \
python3 tools/local_render.py --script qa/product_capture.gd \
  --write-movie build/gameplay-quality.avi --fixed-fps 20 --disable-vsync \
  -- --quality-only
python3 tools/encode_product_video.py \
  --input build/gameplay-quality.avi \
  --output build/OROM-0.5-gameplay-quality.mp4 \
  --report build/gameplay-quality-media.json
```

The focused success marker is `OROM_PRODUCT_QUALITY_CAPTURE_OK`; the full marker
remains `OROM_PRODUCT_CAPTURE_OK`. The existing `--herd-only` mode is retained.
The water/jump section additionally saves native frames named
`gameplay-jump-airborne.png`, `gameplay-jump-landed.png`, `gameplay-wading.png`,
`gameplay-swimming.png`, `gameplay-treading.png`,
`gameplay-water-first-person.png`, `gameplay-water-return.png` and
`gameplay-shore-return.png`. Their presence alone does not establish a pass:
the actual transition checks, clean exit/log, source integrity, rendered view
review and decoded engine-audio review are all needed.

For a source-bound capture, freeze runtime changes first and fingerprint the
checkout, generated assets and official engine before and after recording.
Uncommitted captures remain explicitly labelled local worktree evidence; an
exported source SHA is supplied only for a verified matching checkout.

## Separate matched coast profiling

MovieMaker is deliberately not used to measure performance. The preserved
baseline is the unchanged tracked source at
`200f89d7a3a46e84c674d93ce3d2e8aedd45a401`, staged at
`/tmp/orom-recovery/orom-baseline-04`; its external measurement harness and
previous proof are under `/tmp/orom-recovery/baseline04-profile`. The external
harness uses the same coast setup/sample function as `qa/profile_route.gd`:
1280×720, Balanced, adaptive disabled, configured 30 FPS cap, 0.85 render scale,
18 warmup frames and 60 actual wall-clock frame intervals. The actor starts at
`(0, shore_height(0,7)+0.05, 7)`, yaw 0, pitch −0.18, with the HUD hidden and
initial climate elapsed time 0. No `--fixed-fps` or `--write-movie` argument is
allowed in that comparison.

After the final source is frozen, run the baseline and current coast sequentially
with the same verified engine, resolution, renderer, Mesa library/ICD and
settings, while other engine/render jobs are paused. The historical baseline
report uses Compatibility; it must not be compared to a new Mobile sample as
though the renderer were unchanged. A new Mobile baseline needs a fresh external
run and new output/proof names, preserving the historical files. The missing
ignored baseline assets came from the independently verified 937 prepared archive;
all 230 tracked 0.4 blobs were preserved. This provenance is disclosed, rather than
claiming a byte-for-byte reconstruction of a historical 0.4 APK/import cache.

Before/after validation must include baseline tracked blobs, prepared assets and
their import settings (including `lighting.hdr`), the external harness, current
source, and the exact official engine SHA. Reject mutated binaries, source
changes, error/leak logs and blank/missing screenshots even if a marker appears.
Keep the software-host limitation beside the reported p50/p95, draw calls,
primitives and memory. A shorter frame interval in one sequential sample is
not by itself a controlled phone-performance improvement.

The portable collector is `tools/profile_compare.py`. It defaults to preparation
only. A real run requires `--run`, an explicit matching current commit and a clean
checkout. It creates a fresh evidence directory, verifies the baseline's raw
assets/import settings against its retained proof, and refuses to overwrite any
historical output. For this workspace the final command, after publication and
runtime freeze, is:

```sh
VK_ICD_FILENAMES=/tmp/orom-vulkan-private/lvp-private.json \
python3 tools/profile_compare.py \
  --baseline-project /tmp/orom-recovery/orom-baseline-04 \
  --baseline-evidence /tmp/orom-recovery/baseline04-profile \
  --godot /tmp/orom-fauna-engine/godot-4.6.3 \
  --renderer mobile --commit VERIFIED_FINAL_40_HEX_SHA --run
```

The project/evidence/engine paths are arguments, so another machine can use its
own preserved checkout and official engine. `VK_ICD_FILENAMES` is needed only
when deliberately selecting a private Vulkan driver. The collector fingerprints
an explicit ICD and its available library before/after, compares the observed
engine/renderer/adapter/backend/tick rate and render settings, and retains all
raw logs and samples. Six focused Python checks cover actual Git-blob mutation,
mutable-source symlinks, output redirection, duplicate source metadata and
changed sampler/schema rejection. Seven additional checks require actual pinned
physics implementation evidence and reject missing/generic identities, a real
Jolt class pair, another engine/build, unknown settings and a changed thread mode.

### Observed physics identity and inspection scope

The first actual Mobile pair on `14c6c8215d49e73c56b21c37a4ebb135e00f0c17`
finished both native runs but was **rejected**, because the collector compared
the raw strings `DEFAULT` (unmodified 0.4) and `GodotPhysics3D` (current) literally.
The raw reports, images and logs remain in their original directory and are not
retroactively accepted or rewritten.

The exact official 4.6.3 implementation resolves that difference. Its
[Godot registration](https://github.com/godotengine/godot/blob/4.6.3-stable/modules/godot_physics_3d/register_types.cpp)
(blob `0aae731ea119d0d8323e8aa19a5207c63117885b`) selects `GodotPhysics3D`
as the default. The
[Jolt registration](https://github.com/godotengine/godot/blob/4.6.3-stable/modules/jolt_physics/register_types.cpp)
(blob `f24033dff9cb8330d194f8072b34e3b03156870f`) registers an alternative
without replacing that default. The
[startup fallback](https://github.com/godotengine/godot/blob/4.6.3-stable/main/main.cpp)
(blob `7dc15057ad96bfa86b16ba99621ef1289e074656`) uses the registered default
when the raw setting does not name a registered backend. This is also described
in the [versioned ProjectSettings reference](https://docs.godotengine.org/en/4.6/classes/class_projectsettings.html#class-projectsettings-property-physics-3d-physics-engine).

A real native probe of each unchanged project observed both
`GodotPhysicsDirectSpaceState3D` and `GodotPhysicsDirectBodyState3D`.
A separate explicit Jolt control instead produced the two corresponding Jolt
classes. A second probe confirmed the same Godot identities using each real main
scene's world and existing player body. All successful probes exited cleanly
with the official engine hash unchanged. The generic `PhysicsServer3D` wrapper
name is the same for both backends and is deliberately insufficient evidence.

The corrected collector retains the raw strings and observes those two concrete
classes from the actual sampled world after its measured frames. It requires
the exact official binary SHA, 4.6.3 version/build hash, non-threaded physics and
both concrete identities. `OROM_PROFILE_PHYSICS` in each raw log must match that
report and the final `physics_backend_evidence` receipt. No global alias rule,
baseline setting override or sampler change is applied. A fresh published-source
comparison must pass these checks before acceptance.

Both harnesses set `game.inspection=true`. The reports explicitly record that
these rendering samples exclude persistence autosave, ambient soundscape and
vehicle audio. They are **not a full shipping CPU/audio benchmark**. A normal
single-player soak and actual Android/device audio tests are separate evidence;
neither a short rendering sample nor fixed-rate movie encoding replaces them.

## Focused candidate motion result

A separately copied local snapshot completed the new motion section with
**12/12 checks**, clean exit and an unchanged official engine. It retained the
published `89b6485d1ed5b9313c1d4e9964335bd3ea23105b` NPC code, excluded the active
LR-006 steering work, and included the then-current audio/phone repairs. All
309 copied runtime/QA/project files and 612 asset/import-setting files were
unchanged before/after. This is explicitly a local candidate combination, not
the source of a published APK or a replacement for the final full-movie CI gate.

The real route recorded one 0.951 m jump and supported landing, one automatic
swim entry/exit, a turn, tread, First Person eye about 0.249 m above water and a
continuous return to dry support. There were 33 actual contact events, including
29 water contacts. The MP4 contains 401 native frames, 1280×720, 20.05 seconds at
20 encoded frames/s. Its original stereo 48 kHz mix decoded to RMS 0.02047/0.02082,
peak 0.19959 and zero full-scale samples. These are numerical mix checks;
they do not claim a listening test on the target phone.

The actual First Person water, stroke, jump and landing images were inspected.
The water eye is unobstructed and the landing has visible ground support.
That preserved candidate exposed two presentation defects: the jump HUD icon
remained visible while swimming, and the westward water view showed pale angular
distant shoreline/hill patches. The candidate images remain unchanged. The
first defect is corrected in the following controls update; the terrain defect
is being investigated separately. Final-source render evidence is still required.

The swim HUD now omits jump and phone while the actual local-depth swimming
state is active. Entering water retires only these unavailable action owners;
the original movement and look fingers continue. Keyboard shortcuts cannot
invoke either hidden action. Shallow wading and dry support restore both
actions without reviving a stale press. The unchanged 20 control lifecycle
assertions plus six new real viewport checks passed. The full main-scene
swim/held-object gate passed all 18 assertions, including continuous physical
return to shore and a fresh restored touch producing exactly one airborne jump.
The full/focused movie now additionally asserts both HUD states, making 38/14
checks respectively. Its earlier 12-check focused movie is a preserved
pre-correction observation, not a substitute for those final checks.

## Capture-driven fixes

An initial full-player Phone Focus capture showed a thumb through the screen,
despite an accurate wrist target. The contact pose now turns the palm inward,
opposes the thumb behind the case and places the unused left arm beside the hip.
`qa/phone_hand_test.gd` covers the actual full player, copied first-person skin and
a resident at two headings; native rendered views verify the visible result.

A later moving-cabin view was filled by the headrest. The external chase camera's
world-space smoothing had accidentally been applied to the driver's eye, causing
0.525 m of backward lag. The interior view now follows the cabin directly while
the exterior view retains smoothing. The integrated moving-eye regression measures
zero offset at 4.78 m/s. The final movie includes this moving check. A four-view
full-world comparison then selected a 78° cabin field of view and 0.18 rad downward
default pitch, bringing both analog dials and more of the console into the frame
while preserving the road view.

That wider view exposed a separate seated-rig error: the imported sit clip placed
the shoulders about 0.50 m behind the cushion, beyond the arm chain's reach. Both
wrists missed the wheel by about 0.41 m and projected behind the camera. A vehicle-
only visual offset now places the pelvis on the cushion without changing actor,
collision, seat, eye or exit anchors. The actual moving-player check measures
less than 0.1 mm wrist error; full and first-person skins match. Occupied remote
witnesses use the same visual alignment and driver targets, and nonvehicle seated
poses reset the offset. The final native cabin view visibly contains both hands,
the wheel, dials and road. This is procedural contact, not professional captured
driving or entry animation.

The rejected intermediate captures are not delivery evidence for the repaired
features. A successful final capture must pass the transition checks and undergo
actual image review, followed by the encoded audio/video validation.

**20 frames/s is the movie's fixed encoding cadence.** MovieMaker can take several
wall-clock minutes to render a shorter clip. It is not evidence of real-time
Linux throughput or Samsung Galaxy A35 performance. Device profiling remains a
separate, explicitly scoped task.
