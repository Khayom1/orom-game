# OROM JARVIS 4 — compact NPC transport checkpoint

**Scope:** 40 fictional households / 159 roster identities, **NPCs only**. No world, maps, locations, save changes, integration, stock writes, protected merges, Android build, CI dispatch or release. This is a detached measurement and manufacturing tool. Zero photoreal models formally accepted or integrated here. Rejected V3/V4 looks are **not** used as production art or as a quality benchmark. The first owner photo is a close-detail benchmark only, not a face or texture to copy. The second is a rejected style. GTA VI, Far Cry 5 and the Call of Duty reference are visual/physical targets, not proof that this mobile game meets them.

## What 170 MB means

[Payback 3 on Google Play](https://play.google.com/store/apps/details?id=net.apex_designs.pb3) describes more than 1,000 km². The owner's Android listing screenshot displayed 170 MB. That is an observed advertised download on the supplied device, not a universal download, fully installed size, RAM/VRAM use, or evidence of any implementation technique. The screenshot and its metadata are not published. [Android App Bundles](https://developer.android.com/guide/app-bundle) explain how device-specific delivery can differ. We do not claim Payback 3 uses OROM's proposed techniques or infer how densely that map is populated.

## Verified experiment

An ordinary Python ZIP containing two earlier, rejected test GLBs of the **same Rustam** was **41,979,413 bytes**. A ZIP pooling identical image payloads plus byte-identical buffer views across both was **35,808,939 bytes**: **6,170,474 bytes smaller (14.70%)** using the same deflate level. Its 30 embedded image slots contain 21 unique payloads; it shares 232 distinct repeated geometry views across 502 occurrences. The two inputs (58,598,432 bytes total) were restored byte-for-byte, by direct equality and SHA‑256, in both normal and optimized Python. Eleven unit tests passed in both modes, including corrupted bytes, overlapping views, unsupported image inputs and path/name bounds. See `actual-shared-views.json`. Source art and archive binaries are not republished here.

This is **build/transfer bytes**, not engine install bytes, VRAM, RAM, FPS, draw calls, physics, 159-character prediction, approved game assets or AAA parity. Savings deliberately include no mesh/edit/material change. A scene using the restored inputs is still the old test scene. Performance and physics need their own evidence.

## Reproduce

```sh
python -m unittest -v
python -O -m unittest -v
python pack.py --share-repeated-views --out /tmp/orom-npc-transport.zip \
  --report /tmp/orom-npc-transport-report.json /absolute/input-A.glb /absolute/input-B.glb
```

Use original authorized source assets, not snapshots from games. The optional image-only mode avoids changing the set of shared geometry views. Keep masters immutable and distribution artifacts revisioned.

## Production gates

1. **Art:** preserve author-quality close-up sources. Build age-aware silhouettes and individual's face/groom/clothes; share compatible rig, base maps, and clothing blocks with real variation. Measure lower-resolution maps, morph weights and joint palettes at the intended near/mid distances, not isolated stills at one angle. Use actual same-commit Blender and Godot Mobile views under several lights; no substitution with AI concept art or offline glass/SSS behavior. [Godot 4.6 renderer features](https://docs.godotengine.org/en/4.6/tutorials/rendering/renderers.html) and [visibility ranges](https://docs.godotengine.org/en/4.6/tutorials/3d/visibility_ranges.html).
2. **Mobile size:** for runtime, test shared content-addressed imports, atlases with mip padding, normalized tangent-space normal baking, selective loss-aware map resolution by distance, ASTC/ETC2 and staggered activation/loading. Keep close-portrait assets separate from render-distance proxies. Measure raw sources, compressed delivery, installed assets, loaded working set, and device frames independently. [Godot 4.6 texture imports](https://docs.godotengine.org/en/4.6/tutorials/assets_pipeline/importing_images.html). Do not claim that packaging implies low memory or that Godot Mobile automatically instances the same way as Forward+.
3. **Physics and motion:** retain rig, hit/collision proxy, and locomotion data independently of render mesh/texture LOD. Prove joint mapping, foot/ground contacts, motion blend, capsule sweeps and collision at the same animation time across tiers. Art-byte restoration is not a physics test; scene/device runs and explicit error tolerances are required. Keep missing checks as held rather than assuming parity.
4. **Production scope:** verify a photographic exemplar and separate representative age types before rolling out the accepted style; track roster, author models, rigged models, isolated engine results, and approved assets separately. Source membership: [immutable fictional roster](https://github.com/Khayom1/orom-game/blob/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e/assets/population/roster.v1.json). No homes or placements created.
