# Chashmasor bazaar: offline source

Run from the repository root. The two GLBs are already in `assets/bazaar`; **no build-time script is needed to play OROM**. To make a comparison build in a separate directory:

```sh
python3 tools/chashmasor_bazaar/build.py --out /tmp/chashmasor-rebuild
cmp /tmp/chashmasor-rebuild/bazaar_near.glb assets/bazaar/bazaar_near.glb
cmp /tmp/chashmasor-rebuild/bazaar_far.glb assets/bazaar/bazaar_far.glb
```

The generator writes only those two binary files to the nominated output directory and prints JSON statistics with SHA-256 to stdout. To update the game after review, use `--out assets/bazaar` and reimport the project. Use a separate directory when comparing changes. Do not commit engine-generated import caches or extracted texture duplicates.

## Reproduction

- Linux x86-64; CPython 3.12.16, NumPy 2.3.5, Pillow 13.0.0 (FreeType 2.14.3, JPEG API 6.2).
- Use the local DejaVu Sans Bold font. The default is `/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf`; pass `--font /path/to/DejaVuSans-Bold.ttf` elsewhere. Font SHA-256: `a4c5bc453ca281d90ea079e596da7ae0dfeb5777497c29ec254e76d97ff6f890`. Text is baked into the atlas; no font file is distributed in these models.
- Fixed seeds; no network, external texture downloads, Blender runtime or proprietary game assets. Different JPEG encoders, rasterizers and platforms can change exact hashes.
- Studio coordinates are metres, Y up, +Z at the main entrance. Do not move stalls, posts or overheads without revisiting the static proxies in `assets/bazaar/bazaar_site.gd` and rechecking the two public walking axes. These are render meshes, not triangle colliders.
- One indexed mesh and one opaque material per level. Near: 1536² atlas, 40,662 triangles. Far: 512² atlas, 1,206 triangles. Both are standalone core glTF 2.0, with embedded JPEG, normalized 16-bit UVs, 8-bit RGBA tints and 16-bit indices. The 1536² atlas is intentionally non-power-of-two on the Vulkan Mobile renderer.
- The goods, signboards and labels are visual dressing, not commerce, inventory or payment code.
