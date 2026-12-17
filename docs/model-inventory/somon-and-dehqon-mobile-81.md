# OROM: C01 house and Dehqon pickup refinement

Two existing models independently scored **81/100** in exact paired Godot
Forward Mobile visual review. This is scoped art judgment, not an Android
device benchmark or certification of the rest of the project. The published
Chashmasor map, bazaar, landmarks, traffic and gameplay code remain unchanged.

## Somon and Nigina's house, Chashmasor

Recessed window reveals and inset glazing, layered linen curtains, real
louvred shutters and lightly aged wood/plaster restore depth at pedestrian
distance. Generation remains C01-only; the other 44 out of 48 generated mesh
surfaces match the original semantic fingerprints.

- Four generated C01 runtime caches: 312,098 to 191,938 bytes (−38.50%).
  This is mesh cache storage, not total APK. No new texture files.
- The standard `tools/bake_settlements.gd` build generates the meshes.
  Generated `.res` caches are ignored as before and not committed.
- All 58 collision shapes (classes, transforms, dimensions, enabled state)
  and 10 indexed doors (addresses and poses) compared byte-for-byte with the
  published base, hash
  `043258e0e5167c33c436b75a90ac2ee5af9953dcd1820c782edb2b0cf622fa09` for each serialized comparison.

- Exact actual Main framing from OpenGL Compatibility at 960×540 confirms
  the retained gate, precise address and window/bench context. Its terrain
  foliage differs from Forward Mobile; do not reuse its draw counts as a
  Mobile speed comparison. The paired art score belongs to the exact native
  Forward Mobile fixture. The 16/16 stock integration check includes
  84 civic routes and 36 real gate routes.

## Dehqon rural pickup, Bogiston

The existing CC0 workhorse retains its moves and load fit. Molded seat/dash
surfaces and readable original gauges, worn satin paint, thin window seals
and real door/fender/hood returns avoid the old flat seams without changing
hinges, axle, wipers, steering or cargo anchors.

- Source GLB: 947,300 to 867,444 bytes (−8.43%). Matched Godot model-only
  package: 944,264 to 896,452 bytes (−5.06%). No signed APK or phone FPS claim.
- The exact deployed model SHA-256 is
  `9a73f4fc9b0368c33e8b2182eedcd45e4b393c92d681521a98e06def60ec9c5f`.
  Ten percent fewer imported resource triangles (42,168 to 37,958).
- Same 19 node transforms, critical mechanical arrays and driver-eye
  36/36 gauge visibility. Original 32 driving-check log is byte-identical;
  seven checks on the real streamed route, nineteen instrument checks and
  five audio checks also passed. No edits to vehicle physics.
- Three actual untouched 1280×720 Forward Mobile frames (front, cargo bed,
  and cabin) were recorded in the existing Bogiston location. The software
  Vulkan driver is **not** a physical Android device. The frozen source
  rebuild under `tools/dehqon_refinement` reproduced the deployed GLB exactly.
