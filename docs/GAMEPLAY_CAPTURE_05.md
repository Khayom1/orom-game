# Native gameplay movie · OROM 0.5

`qa/product_capture.gd` records the actual playable scene using Godot MovieMaker.
It drives the shipped input paths: dynamic touch joystick, a second look finger,
HUD phone/camera actions, touch projected onto the physical handset, the Camera
shutter, Gallery, Maps, long/short door actions, keyboard throttle/brake, interior
camera, lamps, horn and safe vehicle exit. Each important transition is checked
at runtime. It does not display prerecorded gameplay or substitute prepared
images for an in-game photograph.

The opening placement and move to the vehicle are deliberately arranged QA cuts
and are labelled in-frame. Other input, character motion, NPCs and vehicle physics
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
uses the exact Godot 4.5.1 binary:

```sh
OROM_GODOT=/absolute/path/to/Godot_v4.5.1-stable_linux.x86_64 \
OROM_RENDER_TIMEOUT=600 \
python3 tools/local_render.py --script qa/product_capture.gd \
  --write-movie build/gameplay.avi --fixed-fps 20 --disable-vsync
python3 tools/encode_product_video.py
```

CI can instead use its existing `xvfb-run` renderer:

```sh
timeout 600 xvfb-run -a godot --path . --rendering-method gl_compatibility \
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
speed, stream properties, PCM measurements and both movie hashes.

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
