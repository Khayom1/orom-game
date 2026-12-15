# Additive steering-pose observation

This observer supplements the unchanged six-view instrument capture. It does
not replace that gate, and its `OK` marker means the observation and mechanical
setup checks completed. Natural palm contact, elbow motion and body clearance
still require inspection of the original images and continuous native sequence.

The replay source is the frozen cabin/VehicleAudio candidate at
`5255771d37ac6a94cc0ef6d6d2c4d0bfb5d985e1`, with the four specifically approved
pose/QA files from `7957a25687de14c0765fb6d49631a640837b9dcb`. The original six-view
script remains SHA-256
`d4aec85d1fe2deb8cff8e81c6f702fd6f35467d0094e060cf933725897aec359`.
The actual source-file inventory is hashed before and after observation.

## Observed behavior and disclosed staging

The fixture places the player beside the original beach SUV, selects its real
door context, and waits for the original boarding/seat animation. The morning
clock is staged. It selects cabin and full-body modes through actual C events,
holds the real brake, and reaches both steering limits with actual A/D events.
Every intermediate draw remains in MovieMaker's native sequence.

A first still records the ordinary third-person camera. It is an exterior
context view, not evidence that the roof permits seeing the entire seated body.
The next three views use a labelled observer outside the open driver doorway,
including the head, pelvis, feet and elbows in the frame. Three passenger-eye
views expose palms, fingers and the wheel at neutral and both limits.

The original stopped/proximity-validated door-hold handler opens the door from
the seated actor for this observation. This inside-seat invocation is explicit
fixture staging, not a claim that the shipping seated HUD exposes that action.
The hinge's actual animation and obstruction test remain active. No fraction,
collider, body pose, hand target, material visibility or camera in production is
modified. The two observer cameras are separately disclosed in every sample.

The JSON retains every observed frame's actual steering angle, torso lean,
vehicle/actor transforms, camera, bones, palm bases and finger-joint coordinates.
Bone centres are not skin-surface measurements. In particular, wrist proximity
cannot establish that fingers wrap the rim or that the palm is correctly oriented.
The source support reaches different amounts of torso lean at opposite locks;
both limits and the continuous return/crossing are therefore retained.

## Launch order and bounded command

Run only after the lead grants the shared engine slot and the original
`qa/cabin_quality_capture.gd` six-view replay has been evaluated. Do not run an
editor/importer against the replay's borrowed immutable input links. Preserve
an existing report/movie/images in a separate rejected-attempt folder before a
new attempt; the observer refuses to overwrite its JSON report.

Use the verified official Godot4.6.3 and the established private Mobile Vulkan
ICD. The local wrapper already verifies the executable before and after.

```bash
VK_ICD_FILENAMES=/workspace/scratch/e1c0a20134c1/toolchain-restored/lvp-private.json \
OROM_GODOT=/workspace/scratch/e1c0a20134c1/toolchain-restored/Godot_v4.6.3-stable_linux.x86_64 \
OROM_RENDER_METHOD=mobile OROM_RENDER_TIMEOUT=285 \
timeout 300 python3 tools/local_render.py \
  --write-movie build/cabin-quality-pose.avi --fixed-fps 20 \
  --script res://qa/cabin_quality_pose_capture.gd \
  > build/cabin-quality-pose.log 2>&1
```

Twenty frames per second is only the movie's fixed encoding cadence. This
software renderer is not GalaxyA35 performance. The fixture uses inspection
mode; any silent or partial inspection-mode mix is not listening/audio evidence.
Do not add a soundtrack. A delivery MP4, if needed, must preserve the native
frame order and disclose omission of the unqualified inspection-mode audio.

Expected outputs:

- `build/cabin-quality-pose.json` and `.log`; marker `OROM_CABIN_POSE_CAPTURE_OK`.
- `build/cabin-quality-pose.avi`, including the real input/door/steering sequence.
- Seven original PNGs: `ordinary-third-person`, `door-neutral`, `door-left`,
  `door-right`, `passenger-neutral`, `passenger-left`, `passenger-right`, each
  prefixed `cabin-quality-pose-`.

The report deliberately leaves `visual_acceptance` null. Review torso/seat and
dashboard clearance, elbow placement, palm orientation, finger wrapping and
inter-arm intersections at both locks and while crossing the centre. Preserve
failed setup/visibility/pose observations. The observation cannot establish natural animation from wrist proximity alone.


## Preserved first actual observation

The original six-view instrument observer subsequently completed23/23 native
checks with its original bytes and ordinary wall-time invocation unchanged.
The added observer completed48/48 mechanical/recording checks on15December2026,
16:38:09.743146–16:39:38.369938UTC, using the disclosed5255771d + four7957 pose
files. Its seven unmodified PNGs and219 ordered bone/pose samples show a real
remaining defect: palms/fingers do not yet grip the rim naturally. This is a
rejected grip baseline, not approval of full steering animation. No production
source is changed by this QA-only checkpoint.

Two earlier failed attempts are retained: the first had an observer lambda
parse error; the second assumed MovieMaker-consumed arguments would remain in
OS.get_cmdline_args. The final observer instead checks the actual movie path,
while the external controller verifies the positive MovieMaker banner and
decodes the produced video.

The final native movie contains222 fully decoded1280×720 MJPEG frames at20/1
fps, covering219 recorded frames plus3 startup/teardown frames. The original
external receipt remains rejected because it incorrectly required every idle
process delta to be exactly0.05s. A separate13-check cadence audit verifies the
actual encoded frame count/rate and Godot4.6.3's documented main-timer physics
jitter: the cumulative observed process time differs by at most0.5/60s from
20fps cadence. This correction does not overwrite the original rejection and
does not approve the visibly incorrect palm/finger contact.

The raw movie was written outside the small project tmpfs to
`/home/agent/orom-cabin-pose-evidence/cabin-quality-pose03.avi`; its SHA-256 is
`845c94cdd7681962d5aea91235a7fea593658fb6f5407ee10ccf5dff17231b99`.
The native JSON SHA-256 is
`8941250d24d68c5fcd1e2a4bc8948db32b252317fd90ecbb92355cc058787520`.
The supplemental cadence audit SHA-256 is
`5a6f09b246d1793a94da654b7204b486e5b3492403af00252d8b88fb475c3a3b`.
The observer code itself remains
`ab1e67e045a67a56545e0e97987d7d5a5092886255978fc386b1e49ad04393b4`.
