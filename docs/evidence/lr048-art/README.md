# LR-048 · Prebuilt palette geometry for the streamed fleet

Isolated against [PR #38](https://github.com/Khayom1/orom-game/pull/38) at
`f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`. That review observed >100 ms native
cold vehicle construction while visiting the 21-car fleet. This slice
separates palette art from live car construction rather than reducing the fleet.

**Pending native acceptance.** This source-only checkpoint contains no compiled
art; it still uses the original generator unless a verified bundle is baked.
An earlier native prototype produced 12 byte-identical templates across
independent processes (699,671 compressed bytes) and passed semantic art parity.
Its first paired gameplay test was **rejected**: Godot reported ownership
warnings on adopted scene nodes, despite a successful process exit.
The transient owner is now cleared recursively before adding any template node
to a live car. A cloud recovery interrupted the clean repeat. Rebake to refresh
source hashes and collect a warning-free ABBA trace and existing gameplay
regressions before publishing generated assets or claiming any improvement.

## What changed

- The original sedan, hatchback, passenger minibus and light-truck art builders
  generate **art-only** PackedScenes offline for the exact catalog palette keys.
  The generated bundle contains no authored collision, audio, scripts, owner IDs,
  doors simulation, cargo state, or save bytes. Its immutable mesh buffers and
  base materials are reused while articulation, paint metadata and per-car
  lighting/physics state remain on the car that owns them.
- The same catalogue/factories still make every actual vehicle. Only parking
  art for nearby valid bays is requested, with at most two outstanding
  background resource requests and six cached templates. A request starts up
  to 106 m away; the existing 68 m physical admission radius, clearance checks
  and four-additional-body cap are unchanged. Only fully loaded scenes are
  retrieved, and only the active instance's geometry is kept by the car.
- Missing or rejected baked art uses the same original generator. This is
  especially important for standalone/non-catalog tests and unbaked checkouts;
  it is not a permission to replace a model or lose a vehicle. Imported SUV
  and pickup paths remain the same. Only the light-truck crate's immutable
  mesh is shared; its load and collision state still belong to each truck.
- No terrain, NPC, seat, road, view-distance, audio, paint choice, map, saves,
  geometry quality, render quality, LAN protocol, signing, workflow or export
  preset is altered. Nothing new is active in LAN.

## Reproduce

With official Godot 4.6.3 in an isolated checkout and the same imported assets:

```sh
godot --headless --path . --script res://tools/bake_fleet_parking_art.gd
godot --headless --path . --script res://tools/bake_fleet_parking_art.gd -- --out=res://build/fleet_art_rebake/
diff -qr assets/rural_vehicle/parking_art build/fleet_art_rebake
godot --headless --path . --script res://qa/fleet_art_parity_test.gd
godot --headless --fixed-fps 24 --path . --script res://qa/fleet_art_trace_test.gd
godot --headless --fixed-fps 24 --path . --script res://qa/fleet_parking_main_test.gd
godot --headless --fixed-fps 24 --path . --script res://qa/fleet_parking_driver_test.gd
```

Copy the *exact same trace script* under the older checkout's ignored
`build/` path and run it there with the same headless/fixed-simulation
settings and fresh synthetic profiles; test in alternating order to reduce
executor drift. This trace logs startup, CPU wall-clock process intervals,
per-body construction and total visit latencies. Measure native process RSS
separately, including loading/decompression work. Headless intervals are not
render FPS, VRAM or Galaxy A35 metrics. Recheck the full combined candidate,
real audio/visual output and a physical handset before approved signing.
Do not use a green source/tree check to waive that requirement.

Manifest hashes identify the exact recipes, source paths, compiler and compressed
bytes. The parity fixture compares all geometry arrays, material properties
and base transforms against direct original construction; separate live hinges
and assemblies still use normal controls. The recipes, original procedural
art and existing licensed material resources are unchanged. The bake budget
is 3 MiB total compressed palette payload, not an allowance to crop textures
or shorten view/render distance. Roll back by omitting this one isolated
optimization, not by dropping the 21-car review in #38.

**Technical references** (Godot Engine contributors, 4.6, checked
2026-12-16 UTC): [Background loading](https://docs.godotengine.org/en/4.6/tutorials/io/background_loading.html)
for status-before-retrieval; [PackedScene](https://docs.godotengine.org/en/4.6/classes/class_packedscene.html)
for ownership and separate instances; [ResourceSaver](https://docs.godotengine.org/en/4.6/classes/class_resourcesaver.html)
for Zstandard-compressed binary scenes. Only deserialization is requested in
the background. Scene ownership, body attachment and resource instantiation
remain on the native main thread.
