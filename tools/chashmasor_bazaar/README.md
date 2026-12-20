# Chashmasor bazaar: mobile art source

Run from the repository root. The standalone GLBs under `assets/bazaar` are ready to use: **no build-time authoring script is required to play OROM.** To reproduce without overwriting the in-game models:

```sh
python3 tools/chashmasor_bazaar/build.py --out /tmp/chashmasor-rebuild
cmp /tmp/chashmasor-rebuild/bazaar_near.glb assets/bazaar/bazaar_near.glb
cmp /tmp/chashmasor-rebuild/bazaar_far.glb assets/bazaar/bazaar_far.glb
```

The generator writes only those two GLBs to the output directory and reports SHA-256, bytes, bounds, triangles and vertex counts on stdout. It uses coordinates in metres, Y up, facing +Z. The independently authored box/convex proxies in `assets/bazaar/bazaar_site.gd` are not derived from triangles and must be reviewed if posts, counter rows, or the aisle widths change.

- Rebuild toolchain: Linux x86-64; CPython 3.12.16, NumPy 2.3.5, Pillow 13.0.0 (FreeType 2.14.3 and libwebp 1.6.0). Both assets were reproduced byte-for-byte on this toolchain. Different encoders/rasterizers may change hashes.
- Default font: `/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf`; override with `--font /path/to/DejaVuSans-Bold.ttf`. Font SHA-256: `a4c5bc453ca281d90ea079e596da7ae0dfeb5777497c29ec254e76d97ff6f890`. Only rasterized lettering is included in the GLBs. No external image, network service, Blender runtime or production game models are needed.
- Near: **2,342,772 B**, 37,527 triangles, 53,762 indexed vertices, **one material/surface**. The model carries a 1280² base-color atlas and a compact 512² roughness atlas. SHA-256: `48776d33911454398e29e8598c9c1cd2d691b6628a2fbdf567ebfd03f08121b8`.
- Far: **153,280 B**, 1,278 triangles, 2,516 indexed vertices, **one material/surface**. The model carries a 512² atlas and the main far silhouette. SHA-256: `a257562a37226ed0c8c430ac18de70f08e8191ca0ebd96a01d3b6a7a74dd4465`.
- Both assets use normalized 16-bit UVs, 8-bit RGBA tints, 16-bit indices, floating-point positions/normals, and embedded `EXT_texture_webp`, verified in Godot 4.6.3 Forward Mobile. The distant model omits roughness texture. No mesh extension or runtime decoder was added.
- Near/far files total **2,496,052 B**, 13.18% smaller than the published bazaar's 2,874,876 B. Close triangles decrease from 40,662 to 37,527 (7.71%) and close vertices from 54,612 to 53,762 (1.56%); far triangles increased slightly from 1,206 to 1,278. These are engineering asset measures, not an Android frame-rate claim.
- Khronos validation: no errors or warnings; one informational notice for the non-power-of-two near base-color atlas. `qa/bazaar_site_test.gd` passes 99 native checks including full standing-capsule sweeps using the actual re-imported visual triangles and unchanged collision proxies, cover checks and near/far switching. The published phone-map service paths also pass including contact tests against the actual visual triangles. The native reference camera test used software Vulkan. This is not a physical-phone test.
- The goods, stock signs and small price plaques are scene props, not commercial or inventory mechanics.

Import by opening the project or by running the official engine's headless editor import. Do not commit extracted texture duplicates or generated import-cache files.

The native close stock now distinguishes five types of fresh vegetables in the existing greens aisle and four sloped stamped breads in their existing trays. No new mesh surface or texture; the 512² far asset and collision file are unchanged. See [placed-market review and acceptance limits](../../qa/panj_market_goods/README.md).
