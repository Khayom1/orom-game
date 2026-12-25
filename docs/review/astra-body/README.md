# Astra G Classic II 2007 five-door: whole exterior refit

The project car remains the original silver five-door hatch, not an unrelated
sedan, three-door, wagon, or an external model of unverified origin. The body,
hood, hatch, four doors, window frames, curved glass, lamp covers, trim and
seals have been worked at the existing OROM physical datum. The stock cockpit,
seats, drivetrain, moving pivots, wheel geometry and collision definitions
are untouched.

| View | Previous driving asset | Refit (native Godot) |
|---|---|---|
| Front quarter | ![](before-front.webp) | ![](after-front.webp) |
| Side elevation | ![](before-side.webp) | ![](after-side.webp) |
| Rear quarter | ![](before-rear.webp) | ![](after-rear.webp) |

[Front elevation](after-front_center.webp) · [Rear elevation](after-rear_center.webp) ·
[Top/front angle](after-front_top.webp). Actual Godot 4.6.3 Compatibility
renders under identical camera, sky, material, native 1100×650 resolution
and production car's no-self-shadow rule. These are isolated asset views,
not physical Android gameplay or an AAA-fidelity claim.

## Shape and provenance

* [GM Poland Astra Classic II 2007 technical sheet, p. 2](https://dixi-car.pl/doc/opel-astra-classic-dane.pdf)
  specifies five-door 4,110 × 1,709 × 1,425 mm, wheelbase 2,606 mm, tracks
  1,484/1,460 mm. A side-elevation raster sample is calibrated by its 357-pixel
  axle separation. Nineteen manually read profile points are included in
  [metrics.json](metrics.json); line width and manual digitization limit accuracy.
  RMS discrepancy of sampled upper profile: **28.13 → 18.32 mm near;
  28.33 → 18.49 mm far**. Illustrative profile fit, not certified CAD.
* Cross-check Thomas Doerfer's [five-door photograph](https://commons.wikimedia.org/wiki/File:Opel_Astra_G_5-doors.JPG)
  and [Classic rear photograph](https://commons.wikimedia.org/wiki/File:Opel_Astra_G_Classic_Heck.JPG)
  (CC BY-SA 3.0; visual references only, no photograph pixels shipped).
* Refit pressed nose and hood rake, wrapped bumper, outer shoulder width,
  rear quarter/tailgate and hatch-glass transition via one continuous car-space
  deformation. Old near/far surface points move by at most approximately 44.5 mm.
  An earlier aggressive trial with overly upturned deck was rejected. Normals
  are transformed by the inverse transpose of the deformation Jacobian.
* The repository's [Astra 501,439-triangle source](../../../prototypes/astra_studio/README.md)
  supplies medium-density real paint skin. Blender isolated and decimated the
  original seven paint groups: monocoque 15,550 triangles; hood 3,537;
  hatch 4,642; FL/FR 1,588/1,589; RL/RR 1,883/1,884 (30,673 paint triangles).
  Restore six original curved panes and headlamp covers; retain existing
  running optical bowls, taillight geometry and lamp materials.
* [SomeKevin's free Astra G](https://sketchfab.com/3d-models/opel-astra-g-f3eed38d0b2143889cbc465769e146cc)
  is CC Attribution but its official download API requires authentication
  (HTTP 401). Google-login flow was unavailable. The exact body variant,
  material set and 2.6-million-triangle geometry could not be verified and
  nothing from it was imported. Other available files were a different
  body type, paid model or lacked strong redistribution provenance.
  No payment, viewer extraction, protected download or game rip.

## Native costs and tests

Actual production StageVehicle rendered using production cache and painting,
scale=1.0 at 1100×650, Godot 4.6.3 GL Compatibility (llvmpipe).
Matched cameras at ~8 m and ~62 m respectively:

| LOD | Native visible draws before → after | Visible triangles before → after |
|---|---:|---:|
| Near | 61 → 61 | 88,108 → 124,980 (+36,872; +41.85%) |
| Traffic / far | 4 → 4 | 14,498 → 14,498 (0%) |

The close cost is deliberate to recover genuinely curved paint/glass rather
than faceted low-detail panels. No added material/surface or runtime draw
calls. Existing 26 m padded-frustum detail gate, walked-to/driven near model,
one promotion per check, shared tier mesh and delayed reclamation remain.
A lower-density intermediate tier might be viable after a matched-frame
quality test at its actual projection distance; no lower quality close model
is approved in this change. Physical A35 FPS is not measured.

Packed near 1,119,440 → 1,609,158 bytes (+489,718), far 341,682 →
366,317 (+24,635). Raw 3,748,224 / 760,944 bytes, both below 4,000,000-byte
loader cap. Separate pinned fair-paint authoring bank: 456,034 bytes, kept
with other prototype masters and excluded from playable export list. No APK.

* Godot production Stage **42/42**: near/far loading, 17 exact pivot
  transforms, original wheel mounts, four LOD switches, seat and instrument
  bindings, lamp rebinding/beam/brake states.
* Tire regression **36/36**, 12,180 indexed corners, ≤0.013 mm native decode
  deviation, verified mip chains. Far wheel vertex displacement zero.
* Independent mesh comparison: **39,631** untouched near vertices exactly
  identical (cabin/controls/wheels), same materials/all node transforms;
  source surfaces 137/8 unchanged. No new degenerate triangles among
  geometries with unchanged indices; normalized normals.
* Blender 4.3.2 BVH: **286/286** per version (242 front/rear door pairs,
  44 door/static-wheel configurations), zero intersections at sampled
  discrete angles. No claim of continuous door/suspension clearance.
* Existing rigid-finish native batching test: zero failures across Astra
  and Corolla near/far. Linux checkout has baseline missing WebRTC
  extension and software audio fallback; these checks require neither.
  [Raw selected test logs](proof.txt).

## Reproduce

Full source master pinned. Medium paint source:
prototypes/astra_studio/viewer/models/Astra_paint_fair.glb.zst.
Optional Blender 4.3.2 authoring:
    blender -b --factory-startup -P tools/astra_shell_paint.py -- /tmp/astra-paint.glb

Live package uses stdlib tools/astra_shell_refit.py in
tools/materialize_district_fleet_art.py. Re-run the existing district materializer
to an alternate output directory when verifying. For independent measurements
(NumPy and zstd):
    python tools/check_astra_shell_refit.py --output /tmp/metrics.json --keep-glb-dir /tmp/astra-proof
    blender -b --factory-startup -P tools/check_astra_door_sweep.py -- /tmp/astra-proof/base1.glb /tmp/astra-proof/new1.glb
    godot --headless --script res://qa/astra_shell_refit.gd
    godot --headless --script res://qa/code36_rigid_finish_batches.gd
    godot --rendering-method gl_compatibility --script res://qa/astra_master_tread.gd
    ASTRA_RT=/tmp/astra-proof godot --rendering-method gl_compatibility --script res://qa/astra_body_draw_capture.gd

The draw capture reconstructs the prior cache with the same production
rigid batching and tyre material preparation.
