# LR-130: detached texture-format probe

**Production finding:** the pinned sanitized vehicle art contains no textures to optimize. The lane rehashes its generated manifest and every one of the 40 bound glTF role meshes (eight models), then verifies zero image tables, texture tables, and textured material slots. The 64 authored material slots do not point at textures; the 40 embedded buffers are geometry, not textures. No asset or project setting changed in the mounted art. **Production texture savings: 0 bytes.**

## What actually ran

Two independent Godot 4.6.3 Linux headless editor imports produced .ctex files for two original 128×128 atlases (opaque and unpremultiplied alpha). The fixed quadrants stress a gradient, narrow/contrasting trim, a hard emblem edge, and fine stencil-like noise. Godot loaded the actual imported variant through ResourceLoader, not a mock compressor. Uncompressed and lossless modes exactly reproduce the reference and each of its seven generated mipmaps. Linux also generated its S3TC and BPTC desktop variants despite the opt-out setting. Of 15 accepted rows, 13 repeat byte-for-byte; the two BPTC companion rows repeat format, sizes and mip geometry only. The opaque BPTC companion actually varied in 112 block-data bytes and 96 decoded pixels between two clean observations (same full-chain size, base RGB MAE 0.79539 vs 0.79628). Its byte-exact gate stays HOLD and the observed hashes and metrics are separate. Color fidelity compares decoded RGBA8 values to the matching native lossless level in stored 0–255 channel codepoints, not a perceptual/lighting score.

| Synthetic content and codec | .ctex bytes on disk | Logical image payload, all eight levels | Base RGB MAE (0–255) | Alpha cutoff flips out of 16,384 px |
|---|---:|---:|---:|---:|
| Opaque / lossless | 10,120 | 87,380 | 0 | 0 |
| Opaque / uncompressed | 87,432 | 87,380 | 0 | 0 |
| Opaque / ETC2 RGB8 | 10,988 | 10,936 | 11.56976 | 0 |
| Opaque / ASTC 4×4 | 21,924 | 21,872 | 0.50911 | 0 |
| Alpha / lossless | 13,172 | 87,380 | 0 | 0 |
| Alpha / uncompressed | 87,432 | 87,380 | 0 | 0 |
| Alpha / ETC2 RGBA8 | 21,924 | 21,872 | 11.55479 | 259 |
| Alpha / ASTC 4×4 | 21,924 | 21,872 | 1.38837 | 58 |

Logical payload is Image.get_data().size() validated against per-mip block counts, not allocation or GPU residency. All channels are reconstructed to 87,380 bytes for the full CPU RGBA8 comparison. Source PNG sizes (26,466 opaque; 32,487 alpha), file sizes, logical payload bytes and decoded bytes remain separate. On these patterns lossless gave the smallest disk file, while ASTC gave the best compressed-alpha RGB error/equal payload among the two mobile formats; ETC2 alpha MAE was lower despite its larger cutoff-flip count. No savings, readiness, or design choice for a real asset follows automatically.

## KTX2 and graphics scope

- A hand-authored, standard unsupercompressed 2D KTX2 wrapper over the *same* Godot ETC2 or ASTC mip bytes retains identical payload and decoded bytes. Its disk sizes were 22,208/22,192 bytes respectively, vs 21,924 for .ctex; a container alone is not a codec or gain. A one-level RGBA8 UINT wrapper also loaded losslessly. Both native Godot KTX APIs matched. A valid 2D-array wrapper and damaged identifier were both rejected (Godot ERR_PARSE_ERROR with distinct loader diagnostics). This does not exercise KTX2 Basis ETC1S/UASTC, supercompression, or glTF Basis extensions.
- Optional separate Mesa EGL/GLES 3.2 surfaceless **llvmpipe software** path actually uploaded the base mip, sampled the compressed texture in a shader, and read back all 16,384 pixels. RGBA8 control and all four ETC2/ASTC rows matched Godot CPU byte-for-byte. Truncating an ETC2 upload by one byte was rejected with GL_INVALID_VALUE. This was not Godot's desktop GPU pipeline, physical hardware, Android/Exynos/A35, target GPU memory, frame timing, device visual acceptance, or an APK.
- If a real texture set is proposed later, use lossless as visual control and gate variants on its actual albedo, cutout/alpha, normal/mask, and mip content. Then separately verify selected format, decoded fallback, upload/sampling, visual seams, residency or driver counters where available, and frame-time distribution on the authorized target build/device. No device gate was moved here.

## Reproduce

Use Python 3.10+, a Git object store containing the sanitized pin and exact Godot binary from the receipt. GENERATED_ART is the read-only generated directory of the existing sanitized art replay, containing its exact manifest.json and eight role subdirectories. The probe writes only temporary projects, caches, imports and byte dumps; none are checked in. Linux EGL/GLES libraries and caller-supported software driver are optional (omit --egl for the portable CPU-only replay).

```sh
python -BO lr130/texture_probe/tests/run.py \
  --godot "$GODOT" --git-dir "$GIT_DIR" --art-dir "$GENERATED_ART" --egl
python -BO lr130/texture_probe/tests/test_evidence.py
```

[Native trace](evidence/native.json) · [Receipt](evidence/receipt.json) · [Separate software graphics trace](evidence/software-graphics.json) · [Observed opaque BPTC variance](evidence/desktop-bptc-observed.json)

References: [Godot 4.6 image import](https://docs.godotengine.org/en/4.6/tutorials/assets_pipeline/importing_images.html), [Godot 4.6.3 importer](https://github.com/godotengine/godot/blob/4.6.3-stable/editor/import/resource_importer_texture.cpp), [desktop override logic](https://github.com/godotengine/godot/blob/4.6.3-stable/editor/import/resource_importer_texture_settings.cpp), [KTX loader](https://github.com/godotengine/godot/blob/4.6.3-stable/modules/ktx/texture_loader_ktx.cpp), [Khronos KTX2 layout](https://registry.khronos.org/KTX/specs/2.0/ktxspec.v2.html).
