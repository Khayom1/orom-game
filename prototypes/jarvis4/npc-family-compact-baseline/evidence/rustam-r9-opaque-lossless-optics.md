# R9 opaque eye pilot and lossless compact replay

**Eye-only pass; whole character still held.** R7E is retained as the previous review archive and is unchanged. R8 used a translucent layer that produced milky pupils under the strong key. R9 keeps the reconstructed, recessed opaque iris and uses ordinary opaque normals plus a tiny radial roughness map to place highlights through the renderer; it does not rely on imported clearcoat, IOR, transmission, or painted glints.

Native Godot 4.6.3 software Mobile/Vulkan, two cameras and two key positions: the R9 iris seats more continuously under the lid and the pupil stays dark. Diagnostic 5×5 central luma medians under the two front keys: R7E 0.21–0.85 out of 255, rejected translucent R8 31.48–52.85, R9 0. Full head retains fixed gaze and unresolved groom/skin appearance. Only the four eye surfaces changed in the ocular comparison; 35 non-eye meshes, skin pixels before the explicit prune, and the 22-joint rig and clips remain unchanged.

## Pinned bytes and independently replayed compact variant

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| R9 opaque | 30,434,312 | `ac5af4878ad43fdf26c6ecb00a49fbacce628f357991362f20776b6b09716132` |
| Unused-eye PNG references removed | 30,210,792 | `fa386fc2eb09d88b4baa9db1b01e13c46ecb0f05f04d3b32228ca9e6fac41981` |
| Pruned/near 4K lossless WebP control | 23,126,940 | `e65c56098026d4433f008f729a99a15393d5cb0463b38c234739da19b5bfd8c0` |

Two texture entries and their abandoned image buffers were removed only after checking they had no material consumers; subsequently all 409 accessor views and 18 material texture source/sampler bindings still matched the input bytes. Five retained RGB maps were encoded with the same tested lossless workflow. All nine remaining decoded RGBA8 hashes/dimensions match before and after WebP in pinned Godot. The combined raw-file change is about **−24.0%**; this is not pack, VRAM, FPS, or device performance.

- Cold exact compact import: 39 skin-bound meshes, 46 surfaces, 22 bones; both idle (4 s) and walk (0.8 s) changed all bones under sample seeks.
- Exact compact model independently replayed the 225-tick, 8-speed slope-free fixture, 465 assertions, 102 planted samples, 0.136 mm max stance drift, and matched R7E’s full JSON outcome except the input artifact hash. This does not qualify turning, slope, live contact or the game.
- Original R9 and the exact compact variant rendered seven matched software Mobile/Vulkan frames after warm-up with the camera prepositioned. All seven PNGs match byte-for-byte, including two front captures, two quarter/key-light views, full body and walking. In an earlier fresh-camera run the first front had 4,101 of 714,400 pixels differ by up to three display codes; the other three frames matched exactly. Settling resolved the observed difference in this experiment only.

No world, gameplay mount, branch merge, device test, APK or distribution change. This path contains evidence only. The directly recoverable R7E review archive is separately retained.
