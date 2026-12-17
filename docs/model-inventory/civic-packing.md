# Civic texture packing experiment (technical verification only)

Reference: exact runtime revision `18be1d6d94d3acd9e60cd90cd4e31ce1369f38b0`.

| Piece | Source (bytes) | Candidate (bytes) |
| --- | ---: | ---: |
| School near | 1,965,748 | 1,772,560 |
| School far | 99,140 | 79,880 |
| Police reception near | 2,031,508 | 2,029,728 |
| Police reception far | 124,120 | 97,688 |
| Hospital near | 2,654,900 | 2,653,120 |
| Hospital far | 169,520 | 134,008 |

Combined 7,044,936 to 6,766,984 bytes (−277,952, −3.95%). Most savings are concentrated in the school near and the three optical shells. Near hospital/reception savings are too small to justify a swap by themselves.

A clean import and 18 matched 960×540 frame pairs were tested in Godot 4.6.3 Forward Mobile (software Vulkan). All output geometry, normal direction, transforms, indices, UV, colors, and surface count tested unchanged. Worst mean per-frame RGB deviation was 0.554/255. Color atlases pass 39.5 dB and 99th-percentile decoded image error ≤8; non-color maps keep decoded pixels exactly. No claim of improved FPS, lowered GPU memory, lossless color compression, or visual acceptance at the new threshold. No Android build was run.

`EXT_texture_webp` is a Khronos-ratified glTF texture format, verified on the pinned engine. The `KHR_mesh_quantization` optional method is rejected by this Godot import build and must not be used for production GLBs in OROM. References: [WebP extension](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Vendor/EXT_texture_webp), [quantization extension](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_mesh_quantization).

Inputs remain unchanged; these are QA candidates, not certified models. Reproduction sources: `pack_textures.py`, `civic80.gd`, `compare.py`, and `paired-webp.json`.
