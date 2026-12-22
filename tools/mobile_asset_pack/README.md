# OROM mobile asset preparation

The animation pooling in `tools/fetch_character.py` is exact. For an independent reproduction after the baseline character assets have already been prepared, create an empty output directory and run from this repo:

```sh
mkdir /tmp/orom-character-check
python3 tools/mobile_asset_pack/compare_legacy.py . /tmp/orom-character-check
```

That command reads the seven generated inputs, writes separate candidate GLBs, and verifies bitwise equality of mesh, skin and motion accessor contents at their original semantic locations. The build tool never pools unrelated mesh/skin and animation data. To rerun the native check, use a tiny Godot 4.6.3 project with the seven unchanged GLBs in `base/`, the outputs in `candidate/`, and separate copies of their original `textures/` directories in both. Do not copy generated import sidecars. Copy `verify_legacy.gd` into the test project's root, do a fresh editor `--headless --import`, and run `--headless --script res://verify_legacy.gd`. This is not an Android build.

Current proof: **57,484,772 → 46,289,472 B** over the seven generated source GLBs (−19.48%); **6,630 tracks and 954,515 native keys** unchanged. The compressed Godot scene files stay effectively the same size, so this is not a 19.48% APK or memory reduction.

`pack_textures.py` is an **offline experimental tool only**, not part of gameplay or the default asset build. It produced [candidate source compression and paired visual evidence](../../docs/model-inventory/civic-packing.md) without changing shipped civic models. It requires NumPy and Pillow with WebP enabled. Use it with separate input/output paths and do a clean native import check. Godot Mobile software Vulkan is not handheld performance evidence.
