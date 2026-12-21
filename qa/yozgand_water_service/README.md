# Ёзғанд – original public tap bank / R2

This is the existing fictional village drinking-water site in `game/yozgand/civic.json`, not a claim about a surveyed well, water treatment or local drinking quality. The three spouts, public apron, separate locked tank, approach, access anchors and flush drain were already in the game. They are not the agricultural ditch. No fabricated stream, sign HUD, interactive fill or NPC is introduced by this change.

The original 428 service triangles now have coherent washable tile, separate metal fixtures, a worn enamel plate reading «ЁЗҒАНД / ОБИ НӮШОКӢ» and three flush grate panels. Distant tank, fenced yard, shed, pavement and 4,066 triangles of common original materials retain their exact original embedded JPEG, UV, positions, normals, colors and winding. A single-material first attempt changed colors in the otherwise unaffected yard: rejected. See `evidence/station-fixture.webp`: four equal-camera sections are **isolated real asset renders**, not full game or phone screenshots.

**Measured:** source +21,868 B; Android-shaped resource overlay +72,671 B Deflate (not APK size), 0 new vertices/triangles across the two surface streams and 0 new collision shapes. Native 480×270 scale 1.0 desktop GL/llvmpipe 4×2 matched views: 4,494 triangles both revisions, visible draw submissions **5 → 10** in the isolated shadowed fixture (one more opaque surface plus shadow submissions). Original 58×56 dry-tank patch exactly identical; 743 other pixels changed beyond 8/255 in that wide view, where the service bank remains visible at the edge. `evidence/native.json` has poses, independent structural checks and exact overlay paths. 94/94 each, including two real tap anchor approaches and six under-spout pail clearances per tap. Fixture teardown reports the same 2×349,524-byte environment textures in baseline and revised software GLES; it is not an Android lifecycle certification. No claim about performance on an A35, potable network simulation, or whole-game comparison score.

Reproduce from repository root, using a baseline copy from commit `3b51203`:

```sh
git show 3b51203:assets/panj_yozgand/water/model.glb > /tmp/orom-water-orig.glb
python tools/panj_public_water/author.py /tmp/orom-water-orig.glb /tmp/orom-water-R2.glb
python qa/yozgand_water_service/geometry.py /tmp/orom-water-orig.glb assets/panj_yozgand/water/model.glb
godot --headless --path . --script qa/yozgand_water_service/structure.gd
mkdir -p /tmp/orom-water-shots
WATER_PROOF_DIR=/tmp/orom-water-shots godot --path . --rendering-method gl_compatibility --script qa/yozgand_water_service/asset_capture.gd
```

The deterministic authoring tool uses Pillow, NumPy and system DejaVu Sans Bold. No external textures, network downloads or copyrighted game assets.

### Stock game before/after
`evidence/stock-game.webp` is a side-by-side from the real stock title → High → Solo → existing water destination, not the detached fixture. Each original capture is 960×540 at scale 1.0, using identical cameras, daylight and fresh saves in the stock Android-shaped shop review pack; software desktop GLES, not the Android handset or the integrated district candidate. All 3,360 pixels in a 60×56 protected dry tank crop were identical. The public approach, three-spout apron and fenced tank each retain the original 28 static shape registry. Visible primitives are identical per camera (97,288 / 116,955 / 172,108); visible draws are 177→182, 198→203 and 267→271. Native hashes, measurements, image difference counts and exact camera transforms are in `evidence/stock-game.json`. To repeat on a fresh imported copy, set `OROM_COMPARE_PROFILE=high` and `OROM_COMPARE_PNG=/absolute/existing-directory/view.png`, isolate XDG_DATA_HOME from game saves, and run Godot with `--resolution 960x540 --fixed-fps 60 --rendering-method gl_compatibility --script qa/yozgand_water_service/stock_capture.gd -- --android-safe-profile`.
