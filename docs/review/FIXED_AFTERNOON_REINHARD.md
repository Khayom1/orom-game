# Fixed 17:00 display transfer — limited verified visual improvement

Scope: the existing `game/yozgand/visit_lighting.gd` fixed-afternoon path only.
The original linear exposure 1.0 / white 1.0 clipped bright specular highlights.
The replacement is the engine's built-in Reinhard mapping (exposure 1.13,
white 2.0), not a new light, change to material roughness, bloom, custom
postprocess, reflection-probe change, or a screen-resolution reduction.
The existing sunlight, ambient light, sky resources, shadow budget,
wetness, and clock remain unchanged. Standalone/dynamic day/night retains
its original mapping.

## Verification

Godot 4.6.3, native 1280×720 (scale 1.0), Compatibility/OpenGL (Mesa llvmpipe).
Matched cameras, geometry, lighting, character pose and materials in every A/B.
Original production scenes/materials were sampled in a **diagnostic authored
asset subset**, not an assembled full-world district. Relative sample placement
is diagnostic, not map-geographic. Samples: actual Yozgand school near scene,
actual Panj H01 housing GLB, actual hospital near scene, production street shader,
and original hash-verified Rocketbox character (two skinned meshes, three
textured materials). Original character source SHA256:
`d100cb52642328a33d66d11a0512e0d5bf64b9a1e17e54da7e6bcc18cbedcb5f`.
No new character asset is redistributed or repinned in this change.

Three actual whole-district rendering attempts stalled before first completed
frame on the available software renderer; consequently there is **no full-world
visual claim**. Native fixtures isolate existing authored assets and dry/wet
road with the actual fixed-afternoon sky and controller. No handset FPS,
Forza-level fidelity, or Mobile/Vulkan GPU performance is claimed. An existing
desktop-only missing WebRTC extension startup warning is unrelated to the
display test. The road fixture emitted two texture leak warnings on exit.

Near-clip counts below are rendered pixels with any RGB channel >=254.
They measure expensive-looking loss of highlight distinctions indirectly,
not physically measured glare or a subjective score. Luma uses sRGB channel
weights 0.2126, 0.7152, 0.0722 (0–255 display values). Geometry counters are
paired engine counters.

| Native sample | Near clips, before → after | Median luma | P5 luma | Visible draws / triangles / shadow primitives (unchanged) |
| --- | ---: | ---: | ---: | ---: |
| Yozgand school | 198 → 159 | 101.42 → 105.93 | 18.85 → 20.66 | 103 / 36,754 / 95,638 |
| Panj H01 | 405 → 369 | 132.91 → 131.96 | 59.24 → 62.03 | 41 / 18,031 / 45,479 |
| Hospital | 875 → 549 | 109.65 → 114.11 | 19.31 → 21.09 | 42 / 40,862 / 114,024 |
| Dry street grazing sun | 276 → 1 | 161.67 → 155.83 | 106.65 → 111.81 | 1 / 594 / 0 |
| Wet street grazing sun | 15,583 → 11,539 | 164.16 → 156.99 | 86.72 → 91.44 | 1 / 594 / 0 |

Paired visual inspection: stronger distinction in harsh road highlights,
readable school/hospital lettering, and neutral natural skin and building
contrast. The sky is softer and slightly less bright/saturated; for example
one unobstructed fixed sample's sky-crop median is 163.94 → 154.24 and P95
220.92 → 193.99, still with visible clouds. Wet reflection remains brighter
than dry, and some wet near-white clipping remains. This is a subtle global
display correction, not a major world art replacement.

A prior Filmic exposure 0.80 / white 2.0 candidate was rejected: school,
H01 and hospital near-clipping increased to 245, 469 and 1,262 respectively;
shaded letter/skin distinctions worsened. Do not integrate the Filmic variant.

## Reproduce

```sh
godot --headless --path . --script qa/fixed_afternoon_display_transfer.gd
```

11/11 passed controller lifecycle checks: fixed light calibration,
native pixels, unchanged sun/shadow configuration, no newly enabled expensive
effects, idempotent IBL/sky retention, resume restores mapping, fixed clock
rejects night, standalone day/night preserves its prior transfer. Separate
raw native sample PNGs, fixture scripts and matched logs were archived in the
review proof bundle. No APK was built.

Godot primary references:
- https://docs.godotengine.org/en/4.6/classes/class_environment.html
- https://docs.godotengine.org/en/4.6/tutorials/rendering/renderers.html
