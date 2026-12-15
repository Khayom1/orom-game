# TERRAIN-01: slope projection and surface continuity

## Product changes

Source baseline is `1cefb799ad4b6519b02ead0aded31d546c5cdf31` (source16). Only the two owned terrain shaders and a new owned include change product behaviour. Terrain arrays, authoritative heights, physical shapes, surveyed roads, bridges, water, buildings, stream jobs/pins/coverage, worker lifecycle and all other gameplay source are unchanged.

1. Exposed upper banks and rural rock use a slope-weighted world projection. Shallow surfaces retain the original single xz projection. Steep surfaces blend xz/zy/xy; their normal samples are reoriented into the real surface basis. The exterior skirt's copied top normal is corrected from actual fragment geometry, for both projection and lighting. Its field variation also follows height. This removes the reproduced vertical texture stretching without deleting the seam-hiding skirt.
2. Rural upland uses the same field wavelengths, stone scale, muted stone tint and exposed-rock pockets as the retained upper shore. The original rural material could cover a steep hillside with a uniform, much brighter pebble layer. The matched slope pair now retains one coherent material family across the original boundary. Existing pasture/riparian tint and wetness remain.
3. The original village's final18m north exit blends its gravel colour and normal into the rural road material using already sampled maps. Coast/cabin/loop-road coordinates and their surface paths remain unchanged.

No new texture, mesh, draw submission or asset download is added by the product patch. The shader uses explicit gradients computed before coverage discard/material branches. Zero-weight projections are skipped without thresholding small weights into visible seams. Rural zero-weight gravel/rock reads are also skipped. Final measured cost is reported separately; fewer reads in a particular branch is not a phone FPS claim.

## First accepted local render checkpoint

Native Godot4.6.3 official `7d41c59c4`, executable SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. Mobile/Vulkan1.4.305, llvmpipe LLVM19.1.7. Actual full main scene at1280x720, Balanced scale0.85, adaptive disabled, uncapped, VSync disabled. Staged cameras, simulation/shader TIME frozen after streaming and content queues settle. Inspection disables save/ambient audio; no listening or shipping CPU/AI claim.

`qa/terrain_quality_capture.gd` checks exact source16 shader hashes. Every side waits at least24 actual draws and12 consecutive identical pixel observations, bounded by60 draws/90 seconds. The first accepted candidate run has22 checks across three pairs: reachable side seam, elevated shore slope, and the explicitly unreachable exterior diagnostic156m beyond the southern world bound. All six captures were opened and inspected. Draw calls and primitives match within each pair. `qa/coast_boundary_equivalence_test.gd` also passed8/8 exact native comparisons.

The exterior diagnostic confirms removal of long vertical texture streaks. **The finite outer boundary remains geometrically vertical.** This patch is not a natural apron or enlargement of the physical world. An apron follow-on needs explicit geometric and visual acceptance; see the proposal.

Eight required native gates had passed at this first checkpoint. Original full-product vehicle travel and the new real two-way walking gate, six further day/night/wet pairs, all five retained render observers and isolated ABBA profiling are still being completed. This section is a checkpoint, not final release acceptance. Android, combined integration and physical A35 acceptance are pending with the lead.

### Preserved evidence

[OROM-TERRAIN-01-first-render-checkpoint.zip](https://chatgpt.com/library?file_id=libfile_0b136b7f317881918916547ff0983202&account_id=bedc8365-da9d-43be-8bce-3927852174b6)

Archive SHA256: `1ce03a7a60876bddd9b4a2b8158679e58949a1509a8947c12079fa9b10ebf374` (7,833,500 bytes). Contains original PNGs, JSON readiness/resource/source hashes, raw logs, official engine/Mesa integrity receipts, and both rejected attempts. Source16 shader copies and their original Git blobs are pinned in `qa/terrain_quality_source16.json`.

| View / variant | Original PNG SHA256 | Draws | Primitives |
|---|---|---:|---:|
| seam / before | a30ef3ba561f053849e8963d2854d40a489a7a812de77ca03cbe041d5bdf5b25 | 60 | 215453 |
| seam / after | 1c2774f62def18cede766d54cf82dd42d1c5896c0d9fd21c7dde8406d7af2bdd | 60 | 215453 |
| slope / before | db971377816a5f6728cd5aae6cdc3869045bf8e86817cde5ce77349df492c8dd | 82 | 187519 |
| slope / after | 825237ae996f18d05a1ca8201f52fd0ab9e0810f61ba9be4cc596b421ca8fc1a | 82 | 187519 |
| exterior-diagnostic / before | 55bc8056a0cacfc8688127f40cb6df48114eb11a17e16802e76e4e24fcc0df52 | 207 | 246981 |
| exterior-diagnostic / after | 97d9af1e69952157373e413395b1802a827b6329dc7305e62a7427a4486bcaf1 | 207 | 246981 |

### Rejected attempts retained

- The first new capture fixture kept dynamic colliders active while freezing time; non-finite transform errors followed. Interrupted and rejected. The fixture now follows the existing coast observer: retain only static support, cross a physics/process boundary, then freeze time. Corrected runs have no such runtime errors. This is a fixture correction, not a modified gameplay system.
- The first candidate compiler rejected reuse of one sampler-argument helper with different filter/texture hints (linear field versus source-color rock). Interrupted and rejected. Separate linear-field and source-color functions now satisfy actual Godot4.6 requirements. A clean error log is required independently of any PASS marker.

## Source/asset provenance and bounded scope

Existing maps only: Poly Haven CC0 `forrest_ground_01`, `coast_sand_02` (Rob Tuytel), `sand_01` (Rob Tuytel), `dry_river_pebbles` (Amal Kumar), plus the existing OROM field and ridge atlas. Original source URLs/raw hashes/processed hashes remain in `assets/visual/asset_manifest.json`, `assets/surfaces/sources.json` and `assets/surfaces/distant_ridges.json`. Existing mipmaps and compression were configured using the unchanged preparation scripts. No new asset license/notice is required.

Generated local wildlife raw source verified, but re-exported sparrow.glb has SHA256 `29d9dea2cb6cafdfb3ecf34455ef768eda000d802635a785442e162b7d959d09`, different from the shared manifest's source16 derivative `7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947`. Its generator rewrote the manifest; that local generated manifest was preserved in build and the shared tracked manifest restored exactly. Both sides of each terrain A/B use the same local bytes. This is disclosed environment provenance, not a complete cached-asset/source16 release equivalence claim. Terrain does not edit Fauna's source or shared manifest.

The shared rural manifest pins the changed rural shader and therefore requires an integration refresh. Its generator does not currently pin the new include. The exact small proposed integration change is in `coordination/proposals/TERRAIN-01.md`; no shared file is edited here.

## Reproduction

Prepare the existing licensed assets/imports/48 settlement bakes as in the unchanged pipeline. Set `OROM_GODOT` to the verified4.6.3 executable and, for a private software Vulkan setup, `VK_ICD_FILENAMES` to the verified local ICD. Then:

```bash
python3 tools/terrain_quality_verify.py --engine "$OROM_GODOT"
python3 tools/terrain_quality_render.py pairs --views=shore,seam,north-road,slope,village,bridge,seam-wet,seam-night,exterior-diagnostic
python3 tools/terrain_quality_render.py observers
python3 tools/terrain_quality_render.py profile --views=seam,village,north-road
```

Run the profile alone, without another Godot/Blender process. The runner rejects runtime/shader/leak errors and hashes actual runtime/assets/import settings before and after. ABBA uses24 warmup draws then60 actual post_draw wall-clock intervals per pass, no fixed-fps/MovieMaker/readback during timing. Raw samples, scale/cap/camera/climate, queues, engine memory, draws and primitives are included. Software-renderer timings do not establish A35 performance, thermals, battery or touch ergonomics.

Original gates and workflows remain unchanged. Every helper checkpoint carries `[skip ci]`; a Draft PR alone would not suppress the unfiltered pull_request build. Only the lead may integrate and run full unskipped source/native/render/Android/soak/signature/ABI acceptance.

## Engine references

- [Godot4.6 textureGrad and explicit gradients](https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/shader_functions.html#shader-func-texturegrad)
- [Godot4.6 spatial NORMAL, tangent basis and compressed normal maps](https://docs.godotengine.org/en/4.6/tutorials/shaders/shader_reference/spatial_shader.html)
