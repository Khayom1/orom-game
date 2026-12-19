# Offline GTA V / OROM reference board (Godot 4.6.3)

A local QA tool, not a feature in the shipping Android HUD. It opens three
operator-supplied pictures. No GTA V media, models, textures or networking are
part of this repository, game or APK. Use a source you have permission to review.
Keep the original Rockstar link, platform/edition, origin and location (when
known) with the report. A reference road is comparable in subject, not the same
place or camera as Yozgand. This is a visual judgement, not a similarity score.

## Capture OROM from stock Solo

Use the **same assembled candidate** twice, a real render display and one fresh
user-data directory per capture. The harness opens the stock settings menu,
selects the requested profile, starts Solo and waits for district and fleet
readiness. Its eye-height inspection camera is repeatable; collision, geometry,
lighting and the exposure of the played world are not replaced.

```sh
OROM_COMPARE_PROFILE=high OROM_COMPARE_POSE=gates OROM_COMPARE_PNG=/tmp/high.png \
XDG_DATA_HOME="$(mktemp -d)" godot --main-pack /absolute/checked-candidate.zip \
  --script /absolute/repo/qa/ultra_reference/street_capture.gd -- --android-safe-profile
# Repeat with OROM_COMPARE_PROFILE=ultra, a new home and /tmp/ultra.png.
```

Supported poses: `gates`, `lane`, `cross-street`, `valley`, `garden-field`. Use the same pose,
renderer/driver, environment and engine for both pictures. Save both
`GAMEPLAY_CAPTURE` records. Confirm the transforms, 65° FOV and rendered sizes
agree, the guard levels are 0, and the active quality/method match the test.
A graphics board is not a frame-time, thermal or physical-handset test.

## Render or inspect the board

Run the external script on a blank Godot project with a real (possibly virtual)
display, **without starting the game or needing an editor import**:

```sh
mkdir -p /tmp/orom-board
printf 'config_version=5\n' >/tmp/orom-board/project.godot
godot --path /tmp/orom-board --rendering-method gl_compatibility \
  --script /absolute/repo/qa/ultra_reference/board.gd -- \
  --reference=/absolute/rockstar-reference.jpg --high=/tmp/high.png \
  --ultra=/tmp/ultra.png --output=/tmp/three-views.png
```

The saved 960×1832 board preserves the full composition and aspect ratio of
each photo in equal-size panels; there is no upscaling claim. When input aspect
ratios differ, the unused panel area stays empty rather than stretching images.
Omit `--output` for interactive inspection: **0** overview, **1/2/3** individual
images, **+ / −** shared center zoom (1×–2×), **Esc** close. The optional output
is the only file this tool writes; keep licensed reference images and exports
private instead of checking them into the OROM source or packaging them.
