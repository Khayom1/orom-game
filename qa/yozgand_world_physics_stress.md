# District physics stress gate

From a candidate checkout, hydrate the district's normal generated assets (including the player/arms GLBs and the image files referenced by them), run the existing Godot import, and export the real Android **resource pack**. Use that same checkout's external test:

```sh
godot --headless --path . --import
godot --headless --path . --export-pack Android /tmp/orom-district.pck
tools/run_district_world_stress.sh /path/to/matching/godot /tmp/orom-district.pck
```

The wrapper changes working directory and project path to an empty temporary directory and isolates all save/config/cache data. Without that isolation a local shader can satisfy an omitted preload, masking a broken shipped world even when the title launches. No test scenes, routes or QA scripts are included in the player's export. The external test taps the real Solo button.

- **Rest:** in a populated scenery cell, count add/remove signals for streamed wood and sign bodies; compare real body and cached primitive IDs across 180 idle physics ticks. This is a scoped no-churn gate, not a claim of zero engine-wide heap allocations.
- **Movement:** press/release the normal movement key, require displacement and real floor contact on an authored paved street.
- **Fast travel stress:** fixture repositions the visitor between nine authored sign sites to stress far-distance activation in forward/reverse order. Each visit must immediately recover a native physics-query hit on that exact sign mesh's contact body; at most nine timber cells and two sign compounds may be resident, the last sign must actually free when leaving, and repeat trips cannot grow the primitive cache. This is not an assertion that the visitor walked the entire route or that arbitrary future furniture types are already covered.
- **Teardown:** return through the normal game menu path; weak references to the two tested streamers must expire.
- **Results:** require exit zero, no GDScript error, and a complete WORLD_STRESS result. The JSON includes stage-specific churn, query/sample counts, peak active solver bodies and pairs, and indicative tick and engine timing. Headless fixed-step timing includes test fixtures; the engine monitor may be sampled infrequently. Never convert those numbers to Android FPS. A desktop build reading an Android pack may warn that the desktop WebRTC extension is unavailable. Solo has no WebRTC requirement; that run is not a multiplayer test.

**Physical Android release gate (separate):** use the exact signed candidate and record its commit, APK hash, phone model and refresh rate. On Galaxy A35, cold-start Solo; stand briefly in the orchard, walk along the street, turn back around a tree, drive from the village toward Panj, return and repeat with a warm cache. Capture frame-time p50/p95/p99, dropped frames over 33.3 ms, peak memory and any startup or reload stutter across the route. Record the Android/GPU renderer and thermal state. Neither PCK boot nor desktop headless timings satisfy this gate.

## Check the exact pack before the stress run

Use the SHA-256 from the corresponding **trusted build record**; the digest pins bytes, not the commit on its own. The verifier checks the prescribed digest, loads eight critical resources (including both preloads omitted from the original export), and runs the same full stock Solo stress in a second clean room.

```sh
bash tools/verify_district_pck.sh godot /tmp/orom-district.pck "$EXPECTED_PCK_SHA256"
python3 tools/test_district_pck_gate.py godot /tmp/orom-district.pck "$EXPECTED_PCK_SHA256"
```

Optional regression fixture: supply `--missing-dependency-pack /tmp/pre-v2-review.pck` to the Python test. A genuine pre-V2 export with both omissions must fail for those named dependencies even when its own digest matches. The basic negative cases use the good pack with a wrong digest, and an empty file with its correct digest. None of these runs installs an APK, accesses the network, or checks a player's save.
