# Foot contact and sand impressions — LR-003

This change addresses the owner's report that sand marks appeared mainly at
night and looked illuminated above the ground. It keeps the finite local
impression pool and ties the player's marks to the evaluated shoe soles.

## Observed causes

The previous footprint material explicitly used `unshaded`. Its brown edge
therefore retained a fixed luminance while the surrounding sand received the
world's changing sunlight and night illumination. Its flat quad was placed
13 mm above one analytic terrain sample. The player's old audio-distance event
also stamped a synthetic left/right offset from the body before the current
animation pose had been evaluated.

The retained native before images show visible daytime marks, so literal
daytime invisibility was not reproduced. The nighttime comparison did expose
391 brightened pixels among 3,800 changed pixels; the daytime pair had none.
That is a visible material edge discrepancy, not evidence of a light source
emitting upward. The first capture's majority-darkening check was too permissive
to reject this edge. The regression now permits at most 2% brightened pixels,
which rejects the recorded old night pair.

## Implemented behavior

`CharacterVisual.get_foot_contact()` reads the current imported Foot bone and
casts a real support ray. The sole calibration comes from the actual weighted
skin and bind poses: the player shoe is approximately 0.132 m wide and 0.301 m
long, with its sole centre near Foot-local `(0.100, 0.063, 0)`.

`BeachDetail.track_player()` runs after Player physics and pose evaluation. It
observes each sole's contact, uses a small release hysteresis and per-foot
spacing, and stamps when the real supported sole plants. It also allows a short
contact window at an actual landing. Walking and running audio cadence remains
independent; an audio event during the running animation's flight phase cannot
create an airborne impression. Disabled control, sitting, swimming and wading
do not stamp. Remaining still cannot repeatedly darken the same mark.

Each accepted impression samples the actual sand collision at its centre and
15 mesh vertices. All samples must belong to the explicitly marked original
shore terrain, remain exposed sand, and have a suitable normal. Raised props,
wood, gravel, grass, submerged sand and unsupported edges are rejected before
the pool changes. The vertex positions follow that real surface with a 1.5 mm
normal bias. The material uses ordinary world lighting, receives shadows, has
zero specular reflection, and draws only its upper face.

The existing nearby NPC distance cadence remains approximate. Its marks now
use the same strict physical surface projection and lighting, but this change
does not claim newly synchronized NPC skeletal footstep events.

## Bounds and fading

The pool remains one `MultiMesh` with 60 instances. Each imprint has 15 vertices
and 16 triangles: 900 vertices / 960 triangles for a full pool, with 840 more
triangles than the old flat quads. The shared RGB-float source image contains
exactly 10,800 pixel bytes; GPU allocation and any driver padding were not
measured. A new accepted stamp updates that fixed texture; there are no
per-step scene nodes, new texture allocations or permanent world terrain edits.

Dry impressions last up to 32 active seconds. Exposed wet shoreline impressions
wash out sooner; rain accelerates age and softens their opacity. The shader
fades continuously, and expired slots are reused. Marks are bounded local visual
effects, not saved or authoritative multiplayer terrain deformation.

## Native validation

`qa/footprints_test.gd` passes 20 checks using the full production scene,
imported skin, actual keyboard walking/running and real terrain/prop collision.
The retained climate gate passes all 15 checks. Its footprint setup now walks
the real player instead of asking an audio event at an invented position to
deposit a mark. The weather illustration still stages its one footprint,
explicitly using the physical projection API and checking the actual GPU
instance transform.

Measured local native results:

| Observation | Result |
| --- | --- |
| Actual walking contacts | 16 across 6.867 m in the staged walk phase |
| Actual running contacts | 4; observed travel speed 4.700 m/s |
| Maximum evaluated sole/support clearance | 35.33 mm, within the 36 mm contact tolerance |
| Maximum horizontal mark-centre/sole projection error | 0.223 mm |
| Maximum sampled vertex/terrain gap | 1.518 mm |
| Triangle interior gap range | 0.854–1.816 mm |
| Unsupported airborne interval | 18 moving frames, zero new player marks |
| Example dry / exposed-wet lifetimes | 31.94 s / 7.06 s |
| Repeated pool stress | 67 accepted marks; exactly 60 instances and 10,800 source-image pixel bytes |

The first idle test sampled before the running body had physically stopped.
That failed assertion is retained. The fixture now observes speed below
0.01 m/s before starting the unchanged idle assertion, instead of changing
braking or weakening the no-new-mark condition.

The first after render compiled cleanly and measured zero brightened pixels in
both day (2,780 changed pixels) and night (4,993 changed pixels). Its new fade
comparison detected a broad background-lighting change against an older night
reference. That failed evidence is retained. The final fixture settles changed
sky lighting and compares each aged, visible impression against a hidden control
at the same elapsed time; it still requires zero visible difference at expiry.
The final repeated render passes all 14 checks, with a clean native exit. The
saved daylight and night views were also inspected: the lit marks remain
readable on the sand, the earlier bright nighttime edge is absent, and the
expired view has no remaining tread. The measured image differences are:

| Matched native framebuffer comparison | Result |
| --- | --- |
| Daylight marked / unmarked | 2,780 changed pixels; zero brightened pixels |
| Settled night marked / unmarked | 2,641 changed pixels; zero brightened pixels |
| Night after 16 active seconds | 54.4% of the initial total luminance contrast remains |
| Night after 37 active seconds | Zero changed pixels against its same-time hidden control |

The expired capture keeps the impression mesh visible. Hiding it is used only
to obtain the matching reference, so the zero-difference result exercises the
shader's actual expiration rather than a fixture visibility shortcut. The
first failed fade reference and earlier images remain separate from this
accepted repeated result. The native walking/running capture stages the initial
player position, observer camera and world clock; it is not unedited gameplay
or a physical-device measurement.

Run the native gates with the pinned engine:

```sh
godot --headless --path . --fixed-fps 60 --script res://qa/footprints_test.gd
godot --headless --path . --script res://qa/climate_test.gd
```

Run actual visual verification with a display and the intended renderer:

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --resolution 1280x720 --fixed-fps 60 --script res://qa/footprints_capture.gd
```

Markers are `OROM_FOOTPRINTS_OK`, `OROM_CLIMATE_OK` and
`OROM_FOOTPRINTS_RENDER_OK`. Reports and images are under `build/footprints/`.
The local visual inspection uses Godot 4.6.3 and observed
Compatibility/OpenGL/llvmpipe, with executable SHA-256 checked before and after.
It does not establish Galaxy A35 performance or an Android-renderer result.
