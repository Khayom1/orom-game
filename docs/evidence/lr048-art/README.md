# LR-048 · Prebuilt palette geometry for the streamed fleet

Isolated against [PR #38](https://github.com/Khayom1/orom-game/pull/38) at
`f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`. That review observed >100 ms native
cold vehicle construction while visiting the 21-car fleet. This slice
separates palette art from live car construction rather than reducing the fleet.

**Rejected as a performance candidate; retain the procedural fleet.**
This source-only draft contains no compiled art. Its isolated warmed prototype
is not suitable for integration: a warning-free visit improved median body
construction but worsened full route time and frame tails, and the next process
reported invalid rendering handles. No compiled bundle is tracked; do not merge
or enable the experiment. Physics, paint, art data and compatibility still have
their prior #38 release gates.

## Native evidence on the exact source

- Godot v4.6.3 official desktop headless, fresh profiles, fixed simulation 24;
  baseline `f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`, experiment source
  `39334135d2a78e0f779ec30300b541e0b6908d1d`.
- Two independent processes generated identical bytes for 12 palettes,
  **699,671 bytes** compiled. Exact manifest SHA-256
  `7c3f6f2944542cd2cf4cddfac471aa1fb83ea9922d352f8a9ead912240ef815f`.
  Synchronous semantic parity passed all variants with no problems.
- An earlier prototype was rejected for node-ownership warnings. This source
  clears the temporary PackedScene owners and the first candidate visit emitted
  no warnings. All seven intended destinations were reachable on both sides;
  the clean candidate attached nine baked bodies with zero fallbacks. Different
  incidental admissions (ten baseline, nine candidate) mean even the following
  construction sample is not paired actor-for-actor.
- The ABBA sequence was rejected at the second candidate process. Godot
  printed `Attempting to initialize the wrong RID` and one leaked dummy mesh RID
  despite exit code zero; the fixture's outer log gate stopped before the second
  baseline. The first error is at `PackedScene.instantiate()` when adopting the
  minibus shell. This does not isolate a renderer implementation or Android
  effect. No passing repeated ABBA result or production improvement is claimed.

| Diagnostic (first clean pair only) | Baseline | Candidate |
| --- | ---: | ---: |
| Main startup | 4.170 s | 4.752 s |
| Startup and seven visits | 12.515 s | 16.773 s |
| Main process wall p95 | 106.409 ms | 210.263 ms |
| Main process wall peak | 328.541 ms | 334.232 ms |
| Per-body construction median | 34.250 ms | 8.698 ms |
| Per-body construction p95/peak | 189.379 ms | 184.548 ms |
| Linux peak RSS | 413,516 KiB | 414,344 KiB |
| Template requests/resident peak | — | 2 / 6 |

The adoption fixture exposed an error that deterministic baking and synchronous
parity cannot detect. Avoid loading render-resource-bearing scenes concurrently
in a replacement; isolate class load, render resource creation, node attach and
save application timing. Only a fresh matched route with bounded resource costs,
normal driving/LAN coverage and no engine errors can qualify another candidate.

## Isolated experiment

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
