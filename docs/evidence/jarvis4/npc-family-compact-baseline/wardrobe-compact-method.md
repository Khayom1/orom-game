# Rustam C02 NPC wardrobe transport witness

Static, standalone NPC wardrobe comparison. No game, shared branch, skeleton, player or collision implementation changed.

- Editable C02 master SHA-256: `48e8a76173956a0700987ae81c813d7804c0b295031b45240629886d9d4924d1` (3,598,711 bytes including authoring/fit/studio data; not interchangeable with the runtime payload).
- Derived non-destructive wardrobe study SHA-256: `aca6a954fe97afa210e488e76eaae8140562c9e598d3332bbeb50c0abb59cc05`. The author master remains unchanged.

| Variant | GLB bytes | ZIP bytes | Triangles | Mesh instances / potential surfaces | Shared color + normal maps |
|:--|--:|--:|--:|--:|:--|
| `baseline-2k.glb` | 15,650,932 | 11,622,555 | 390,732 | 146 / 146 | 2 × 2048 × 2048 |
| `compact-2k.glb` | 9,501,440 | 7,705,461 | 168,868 | 22 / 22 | 2 × 2048 × 2048 |
| `compact-1k.glb` | 6,083,500 | 4,295,610 | 168,868 | 22 / 22 | 2 × 1024 × 1024 |

Versus the measured baked baseline, compact 1K cuts GLB bytes by **61.13%**, ZIP bytes by **63.04%**, evaluated triangles by **56.78%**, and potential surfaces by **84.93%**. ZIP deflate was byte-exact on extraction; load scene assets from the GLB, not the ZIP. Surfaces are not observed draw calls. Two uncompressed RGBA8 textures total an estimated 32 MiB → 8 MiB before mips, not measured device memory.

### Exact payload SHA-256

- `baseline-2k.glb`: `bc7de9872e185c80c744e79c196f3ac3aa3866d1a7f09f328a62f849b714587d`. ZIP: `ac764a5c41e78c8fef6198a061876b88adb6f48a0fc3831c9bdca9b6baa79b71`.
- `compact-2k.glb`: `fbb49fd5a4dde5639e6a924d8ba354b96eab7d4e0e4af4fa0be7813f5d1f1847`. ZIP: `0f4115951c93e82e48a5d6a4b280af829f4ad6dace606bb54416991ea46415a1`.
- `compact-1k.glb`: `5e0cdf5960895a968890afb51463a34cbebef7ee623d2779607cc77e290186e5`. ZIP: `63cc8f22fb2edb85ec2740c155c77265b859b60338a8ceba7f11e945deb2023f`.

### What was tested

Selected broad panels were simplified, small seam/cuff geometry is retained, and redundant hidden full thickness shells are replaced by their rims in selected panels. The portable files share one actual baked color atlas and one tangent-space normal atlas. The 1K and 2K compact versions have bit-identical decoded position/triangle-index data and transforms.

Blender 4.3.2 Cycles CPU reopened all three GLBs for matched 620×560 near and 640×720 perspective mid views (about 6.1 m). The first round trip looked visibly pale/glossy and was **rejected**: the default exporter discarded C02's small sheen weight, leaving an unweighted sheen color. A transport-only linear sheen tint correction brought near cloth-region mean absolute difference versus C02 down from 27.88/255 to 0.412/255 for the corrected baseline.

For the corrected compact 1K versus corrected baseline the corresponding near/mid errors were 0.468/0.086 of 255 and the measured silhouette IoU was 0.999666. Comparing the 1K and 2K compact variants alone gave near/mid errors 0.156/0.020 of 255 and identical thresholded masks. Visual inspection of the tested stills retained the collar, pocket/button reading, cuffs, hem and boot contours. This is confined to the tested staging/angles, not a general perceptual or owner gate; target lighting, deformation, filtering and high-frequency detail still need scene testing. At the tested NPC views the 1K option is the smaller candidate; keep 2K as a fallback, not as an automatic global texture replacement.

Independent static import used official `Godot_v4.6.3-stable_linux.x86_64`, version `4.6.3.stable.official.7d41c59c4`, SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`. All three exact payloads imported via GLTFDocument headlessly with the engine counts in the table and zero physics nodes. **This is not target rendering or a physical Android/Galaxy A35 test.**

The 1K payload was also reimported into the exact standing C02 fit stage in Blender: 189,876 body-facing rays and 22,556 independent overlap rays gave no exterior skin/waistband flags in the declared bands. Native reduction kept the reference body vertex digest unchanged. The sampled closest-surface 95th percentile was at most 0.184 mm across the selected contact zones, with a 2.85 mm maximum. These rays test rest-fit coverage/position, not moving cloth contact, ground reaction or collision authority.

Not verified: skinning/rig inheritance, motion/deformation of these exact compact payloads, integrated scene budget, collision/physics calibration, runtime frame times, mobile graphics, physical devices or owner visual approval. No APK or binary publication is claimed.
