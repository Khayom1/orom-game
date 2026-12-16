# LR-101 · Суман · shared clinic atlas, exact art

Optional source variant for the fictional Suman clinic. The pinned
[stock near and far GLBs](https://github.com/Khayom1/orom-game/tree/8e6b7fefacc2710a685c742ac873347f978f840e/docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic)
embed the same 512×128, 996-byte enamel PNG and use exactly the same
sampler and material settings. This variant keeps one exact external
`suman-enamel.png`, referenced by both separate standard glTF files.
It adds no glTF extension, lossy compression, texture repack, UV edit,
geometry edit or extra material draw.

Each default scene still has just its own tier. The two `.bin` files are
byte-identical to the original geometry portions, with the same
positions, normals, vertex colors, UVs, order, scene nodes and winding.
The mesh and material counts are unchanged: **5,880 / 1,336 triangles**,
**11,812 / 2,676 vertex records**, and **two draw primitives per tier**.
Exact pinned source reconstruction and five emitted-file hashes are in
[the contract](shared-atlas-contract.json).

## Exact payload, conditional native benefit

| Complete RGBA8 chain, ten levels | Original separate textures | Candidate shared texture |
| --- | ---: | ---: |
| Both tier resources resident, one image per original file | 699,064 B | 349,532 B |
| Only one tier resource resident | 349,532 B | 349,532 B |

The **349,532 B (341.34 KiB)** reduction applies only if both tiers are
resident, the original importer allocates two images, and the candidate
importer shares one. It includes actual reference texel bytes from
512×128 down to 1×1, not padding, descriptors, upload staging or driver
allocation overhead. The two GLBs total 455,108 bytes versus 453,973 bytes
for the five glTF/BIN/PNG files, but disk size is not the objective.

* [Complete mip receipt](mip-evidence.json): original and shared PNGs have
  identical binary bytes and exactly the same decoded texels and all ten
  reference RGBA8 levels. The integer box filter is a controlled reference,
  not the native color-managed mip generator.
* [Software GLES receipt](software-gles-evidence.json): Mesa llvmpipe
  accepted two independent vs one shared immutable RGBA8 texture objects,
  reported each level's dimensions and internal format, and read back
  all respective texels exactly through offscreen framebuffers. This is
  not measured resident memory on a physical GPU or in the game.
* [Blender import receipt](blender-evidence.json): four combinations
  (both import orders, packed or external), with two distinct Image
  objects before and one after, exact imported geometry/material/UV/texture
  values. An identical PNG at a second URI intentionally returns to
  two image objects without changing pixels.
* [Fixed-camera visual receipt](visual-evidence.json): all 8 established
  clinic geometry/mask/albedo/lit comparisons match on the GLBs
  re-embedded losslessly from these external files. Entry frames still
  use 2,718 / 1,710 real enamel pixels in near/far.

A pilot two-scenes-in-one-GLB structure was rejected: the tested Blender
importer put both mesh roots into the same desktop scene. This handoff
keeps the tiers independently loadable rather than hiding a second draw.

## Select and roll back only the visual pair

Keep the two `.gltf`, two `.bin` and single shared PNG at the exact relative
paths in the contract. Use one visible LOD, force near before approach,
occupancy, visibility or uncertain visibility into the room, and preserve
the existing LOD handoff. No new gameplay, geometry, furniture or signs.

Keep the separately reviewed
[clinic porch and route contract](https://github.com/Khayom1/orom-game/tree/04ad5381a6babcd1660f4a0ce921ead7d085ff93/docs/evidence/lr053-rural-assets/asset-pack/lr087/clinic-porch-v2),
including its one set of **21 fixed boxes** unchanged across tiers. This
variant does not replace it or bypass native activation. If the candidate
duplicates texture resources, changes sRGB/alpha/mips/filtering, cannot
resolve the one canonical PNG, or does not pass the current native visual
and interaction gates, retain or restore the **two original embedded
GLB visuals only**. Preserve the current accepted porch, route and
occupancy conditions. Never revert to the obsolete broad 2.506 m roof
proxy. Defer the site when no compatible baseline is approved.

No Godot import, world placement, GPU driver measurement, Android package
or Galaxy A35 FPS result is claimed. Confirm actual resources, visual
sensitivity, native importer settings and device memory before adoption.

## Reproduce

With the exact original source GLBs and this folder, Python 3.10+:

```sh
python3 -I -B share_atlas.py --source /path/to/pinned/clinic
python3 -I -B share_atlas.py --source /path/to/pinned/clinic --output /tmp/orom-clinic-replay
# Optional established LR-097 fixed-view replay, using its two pinned reference files.
python3 -I -B visual_replay.py --source /path/to/pinned/clinic --candidate "$PWD" --visual-reference /path/to/civic-visual-v1
# Optional software Mesa EGL/GLES 3.2, no hardware required:
python3 -I -B software_gles.py --source /path/to/pinned/clinic --candidate "$PWD"
# Optional fresh Blender background process:
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python blender_shared.py -- --source /path/to/pinned/clinic --candidate "$PWD"
```

The optional Blender `--duplicate-path-control` points only to a separate
scratch copy: duplicate the exact PNG under a second filename and make
only the scratch far glTF point to that copy. Never modify these frozen
candidate files. The CPU replay checks 31 refusals, including swapped
tiers, altered UV/positions/winding/colors/normals, changed mip policy,
duplicate draw, damaged image or buffer path, and stale mip evidence.
Original and derivative art retain the source clinic's licensing.
