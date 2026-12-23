# Code33 overnight visual integration — 23/24 December

Preserves the Code33 seven-model regional road roster, 10 taxis, four legacy
player-driveable cars and the new BMW M5 CS (Solo). Work builds on the published
BMW integration tree at efdd3123c4b7ef2a76f18dad9b72908cd40ed488. Does not alter
main, worlds' source geography, road/collision locations, player or NPC
behaviour, saved games, or native screen-resolution policy.

Implemented independent visual lanes:
- Regional architecture: 279 actual Yozgand footprints, 239 western Dehbaland
  buildings, and 433 corridor exterior candidates; 5,405 fitted window and 951
  door details in the measured record set. Existing authored 34 homes/civic
  scenes received careful PBR material and texture filtering refinements.
  All original west base/collision data and 33 page names/bounds preserved.
- Exposed mineral soil/gravel variation, native sidewalks/grout normal relief,
  and four real walk materials, across the existing route and native region
  ground. Real 4K×1K foliage atlas was rerasterized at source with wind for
  leaves, root-fixed geometry and species-aware detail. Existing 1,787 roadside
  plant transforms and all original geometry are unchanged.
- High native Ultra lighting: 4,096 shadow atlas, stable shadow cascade blending,
  256-pixel filtered sky radiance and one-shot local geometric reflection probes.
  1,440 camera requests resolved in 25 frustum computations with 1,415 exact
  reuses in the controlled test. Native resolution/4× MSAA retained; SMAA only
  when the original multisample allocation isn't possible.
- Actual seven existing road-vehicle types (14 near/far shells) and 12 resident
  rigs retain their geometry; paint, optical glass, roughness atlas, hair and
  fabric response improved. Only two tiny extra authored material maps.
- Panj market gains original 2048² tangent relief derived from the existing
  author-owned procedural height field; all old binary vertex/index/atlas bytes,
  37,527 triangles, 52 collision primitives and near/far behaviour unchanged.

Validation: source and host-native headless resource/geometry/physics checks,
not a rendered frame review. The installed official Godot 4.8 was used and
the existing Android CI version 4.6.3 was downloaded from the official Godot
release and checked against published SHA512. Combined tree native 4.6.3 passed
regional architecture 962/962, environment 1304/1304, pavement 39/39, arrival
61/61, traffic/material 380/380, Ultra policy 22/22, BMW fixture 16/16 and real
BMW stock parking/driver/passenger 23/23, plus final stock Ultra title → Yozgand → Panj → title lifecycle 9/9 with 53 captured meshes/lights. The isolated actual market scene
passed 99/99 on both engines and the new tangent normal material check.
Combined 4.8 repeated regional 962/962, Panj architecture 361/361 (existing
baseline material and geometry reference only, absent baseline fixture noted),
traffic 380/380, Ultra policy 22/22 and stock Ultra lifecycle 9/9 before final
environment merge. Original generated character/sound and Linux WebRTC
resources are not fully present in this local development checkout.

We do not assert the absolute maximum visual quality of Godot or a GTA score:
GPU output and actual Galaxy A35 thermal/frame-rate measurements are not
available. Prior software Vulkan runs never completed a single screenshot.
New visible geometry and material work instead needs a real graphics
validation and Android sustained-frame-time test (target 30+ FPS, native
2340×1080, no automatic resolution or feature reductions). No final APK
or device test was produced here. Existing Android workflow remains the
place for release verification; no paid resources or workflow quotas were
consumed by this source-only publication.
