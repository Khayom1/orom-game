# LEAD-CABIN-01 — original instrument readability

Candidate based on `1cefb799ad4b6519b02ead0aded31d546c5cdf31`. Source16's actual
`gameplay-driving-cabin.png` showed blank dial faces, coarse ticks, and centred
rectangular pointers. This change is limited to a more readable physical cluster.

The original SVG atlas has labelled 0–120 km/h and 0–6000 RPM scales. Each label/tick
uses the same 215° start and 250° clockwise sweep as its pointer. The existing
simulation still provides speed and engine RPM; reverse uses speed magnitude,
an engine-off tach reads zero, and the existing headlamp switch enables subdued
backlighting. No fuel/temperature/odometer reading or mirror feed is invented.
The 120 km/h and 6000 RPM endpoints are scale reserve, not a claim of attainable
vehicle performance: the existing SUV model governs forward speed near 79.2 km/h
and its existing derived engine signal clamps at 4800 RPM. Replicas continue to
use the existing speed/engine model; no additional LAN telemetry is invented.

Rounded small bezels and tapered pivoted needles replace the flat treatment at
the existing authored centres. Both the Sarband 4×4 and inherited Dehqon pickup
use those same centres. Collisions, doors, seats, steering targets, controls,
forces, save format and LAN protocol are unchanged.

## Correct depth and narrowly edited original models

The former disc/tick geometry projected almost as far forward as the wheel
controls. Placing a texture on top would cover the steering hardware. The new
faces therefore sit at local Z = −0.4705 m, needles at −0.4690 m, and hubs at
−0.4675 m, behind the wheel controls/spoke fronts and in front of the original panel.
The centres remain X = −0.59/−0.39 m and Y = 0.62 m.

`tools/cabin_quality_model_patch.py` removes exactly the obsolete disc/tick
triangles from two Cabin index arrays per model. It preserves every original
binary byte, including positions, normals, UVs and unused old indices, then
appends replacement index arrays. The rest of the glTF metadata is unchanged.
The proof stores the original JSON and the length/hash of the retained binary
prefix, so validation reconstructs both original source16 GLBs byte for byte
and re-applies the strict filter. Mutation tests reject a changed door hinge,
material, vertex, replacement index or proof count. The original generators
also omit these old dials for future rebuilds; this change does not re-export
the rest of either vehicle through Blender.

| Original model | Before triangles | Removed dials | Candidate model triangles |
| --- | ---: | ---: | ---: |
| Sarband SUV | 57,804 | 480 | 57,324 |
| Dehqon pickup | 42,600 | 432 | 42,168 |

The exact old/new file hashes, retained binary hashes, changed primitive
indices and reproduction metadata are in
`assets/vehicles/instruments/model_patch.json`. Both untouched original GLBs
were also preserved outside the candidate worktree before applying the patch.

## Budget and provenance

The complete new instrument assembly is four opaque draws, 1,302 triangles, no
shadow casting, light nodes, viewport or processing callback. The old pair of
needles had two draws, so the intended delta is two close-range draws per visible
car. After subtracting the removed dials and the former 24-triangle needles,
the net geometry increase is 798 triangles for the SUV and 846 for the pickup.
All geometry and one 512×256 atlas are shared across cars; each car has its own
two stateful materials. Geometry culls at 8 m. The atlas has a conservative
699,052-byte uncompressed RGBA mip budget; actual imported/platform allocation requires the
native renderer report.

`tools/cabin_quality_assets.py` creates the actual SVG from original vector paths,
including font-free numerals and unit glyphs. `assets/vehicles/instruments` records
CC0 artwork attribution, hashes, dimensions and calibration. No new external
asset, manufacturer mark, licensed Toyota replica or paid service is used.
After the ordinary first Godot import, run
`python3 tools/cabin_quality_assets.py --configure-import`, then the ordinary
reimport. It changes only the generated atlas import option, enabling actual
mipmaps without creating a second runtime copy of the texture. The native gate
checks the imported image and its byte budget.

## Acceptance state

The original focused native run passed 19 checks, the retained SUV gate passed
41 and the pickup gate passed 32, with clean exits on the pinned Godot 4.6.3.
The imported atlas has nine mip levels and exactly 699,052 image bytes. An initial
native fixture sampled `physics_frame` before the vehicle's visual callback:
20.68818 km/h was the previous display while current physics was 20.77182 km/h.
Sampling after that existing callback gives exact agreement; the 0.001 km/h
tolerance was retained. The failed report and source are preserved separately.

The first Mobile attempt was rejected because 19 generated CTEX files had zero
headers. Their raw sources, cache paths and complete import settings matched the
previously rendered hand worktree. Only these generated caches were replaced;
bad bytes/hashes and per-file verification are retained. The corrected six-view
Mobile run exited cleanly in 98.96 seconds, but is **visually rejected**: the
default additive emission made night faces white and unreadable. Later images
showed correct steering occlusion and pickup alignment; the first cold idle
view lacked visible arms and is not accepted as driver-pose evidence.

The bounded material correction now explicitly multiplies the face atlas into
emission. The capture observer measures actual numeral/background contrast and
waits for actual driver wrist contact plus visible forearm pixels before its
cold idle still. These are observation/readiness checks; they do not reposition
hands, alter the camera, hide steering hardware or change animation.

The final six-view capture of exact candidate `1e3b1023b77fc992de4cd021fcb675e43cb6f03d`
completed in 70.79 seconds on actual Mobile software Vulkan with unchanged source
and engine bytes. All six original PNGs were inspected. The dark face and subdued
night backlight are now distinct: the measured numeral maximum is 0.480984 and
blank-face median is 0.060522. Daytime markings, actual speed/RPM response,
steering-hardware occlusion and parked pickup alignment passed. The corrected cold
idle frame contains both real forearms after three actual drawn frames.

**Overall capture remains rejected: 22 of 23 checks passed.** At steering angle
−0.509954 rad (wheel rotation 4.589586 rad), the unchanged full-turn hand solver
leaves the right wrist 97.55 mm and left wrist 49.36 mm from their original wheel
targets. The right forearm projects below the image. The original 35 mm tolerance
was retained; no hand mesh was hidden or repositioned. Straight driving and night
skin-contact checks passed. This isolates a real steering-contact issue for the
lead's separate character/steering correction; it does not claim that correction
is complete. The raw failed report, camera/vehicle transforms and all six PNGs are
preserved in `OROM_cabin_1e3_final_capture_steering_rejected.zip` with its hash in
the evidence manifest. There were no runtime errors or resource-leak warnings.

The instrument appearance is a scoped improvement; this is not an accepted whole
cabin release. The one-line material change leaves the force, seat, door, control
and hand-target functions byte-identical. Final integrated CI must bind all results
to the combined commit. No device performance claim follows from these tests.

Planned native gate: `godot --headless --audio-driver Dummy --path . --script
res://qa/cabin_quality_test.gd`; marker `OROM_CABIN_QUALITY_OK`, report
`build/cabin-quality.json`. It exercises actual entry, idle RPM, driven speed,
braking, exit, lamp response, inherited pickup alignment and resource limits.

The separate `qa/cabin_quality_capture.gd` renders the actual main scene from
the existing driver eye, with ordinary entry/accelerator/brake/steering input,
straight and turned wheel, day and night lamp states, and the pickup's authored
eye. The player approach and day/night clock are disclosed staging. The parked
pickup view verifies alignment; it does not claim a second driving session.
Images must be inspected before this candidate is accepted. Its Mobile software
renderer results are not Galaxy A35 performance or acoustic evidence.

The household asset manifest intentionally remains unchanged in this isolated
candidate, so `python3 tools/settlement_assets.py --check` will report the changed
shared SUV hash. The lead integration must run `python3 tools/settlement_assets.py`
on the combined source tree, then verify it. This is a provenance update only;
the existing baked settlement geometry is not changed by the dial refinement.
