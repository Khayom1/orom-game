# Rustam R7D compact animated pilot — visual hold

## Exact files and measured size

| Form | Bytes | SHA-256 |
| --- | ---: | --- |
| R7D portable PNG control | 32,669,592 | `8292d32a62af2bcc81a16f564ce7b16e01aacf3c202fd247097375ecddf9b266` |
| Near candidate with packed weights, PNG | 30,118,820 | `d4eddad7b029b932b63f35d19526e25a6b7688756c310023f06ebb8c747bc574` |
| Same near candidate with six lossless WebP images | 22,917,776 | `5adaccd3e81d239e824476fba16cdcf71a20db1c0586f7b561fe06ca56fd0849` |
| One-file ZIP, exact lossless restore | 16,505,834 | `0f5a6279836021a867eeb1dee7945fc1a3f5ce71f48037aee56db82f20b020c4` |

The near raw GLB is 29.85% smaller than the R7D PNG control. It retains all three 4K skin maps. On pinned Godot 4.6.3 official build 7d41c59c4, every one of ten imported image dimensions and decoded RGBA8 SHA-256 hashes matched between the control and the near WebP. PNG→WebP only for RGB images with no nontrivial color metadata, selecting smaller candidates and requiring exact decoded RGB identity; rewrite `texture.source` to `extensions.EXT_texture_webp.source` and use the required extension, with no duplicate PNG fallback. Packed weight values had maximum normalized absolute difference 5.903e-8 across 212,628 vertices. This format is verified in the specified Godot, not as universally supported glTF.

An independent same-camera Mobile software Vulkan comparison on earlier R7C applying the same texture method found its full frame byte-identical and its portrait differences at no more than 1 display code (p99 zero). R7D's static renderer capture used the PNG control; the exact near WebP was cold-loaded headless. Neither result is physical Android or installed package size.

## Movement and limits

- The exact near WebP instantiated 37 bound meshes / 44 surfaces / 22 bones; both idle and walk changed all 22 bone transforms under multiple sampling phases. The simple independent capsule-plus-model and capsule-only traces matched for all 145 ticks at identical origins, including floor and wall, with idle selected after blocking.
- R7D source passed 72 sampled poses (48 walk + 24 idle) without the earlier hand/apron intersections. Separate source and 91-check native sole/controller replay were run against the D PNG control and its near/mid PNG variants: observed 1.12 m stride at 1.4 m/s, stopped at 1.29823 m for the 1.30 m wall limit. This is a detached controller test, not scene gameplay or a whole-clothing pass.
- R7D revised groom and a compact outfit reduced C→D from 503,687→292,077 triangles; this changes art and is not an equivalence test. Longer-distance 2K normal/roughness variant remains separate; not used here.
- No world, stock game integration, PR, merge, APK or device validation. Close-up neck and hair still fall short of the first photographic reference. Not a finished character or a completed household. Only this receipt is committed; the preview archive and Blender source are stored separately.

**Independent follow-up:** The exact near WebP passed all 91 sole/controller checks in the same detached Godot 4.6.3 fixture. Compared with the PNG near, all recorded fields except the file hash were identical, including 508 checked sole vertices per shoe, 15 stance samples per shoe, 72 ticks, 1.12 m stride and 1.29823 m wall stop.
