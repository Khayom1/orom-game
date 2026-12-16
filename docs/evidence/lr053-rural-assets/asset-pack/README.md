# OROM · Orchard and river edge

[10 original GLBs](../../../../assets/rural/reference_pack_lr053/) · [inventory and hashes](../../../../assets/rural/reference_pack_lr053/inventory.json) · [reference decisions](../references/README.md)

**Review only.** J2-ASSETS from `e9421b6f6cc0d0ed65f31fcba5396abb15728cd9`.
No existing model is replaced. This is an isolated asset inspection, **not** a
Godot or Android capture. The new forms are intentionally low-poly; color,
scale and motion still need comparison against the real lighting and wind.

![Five pairs rendered from the committed GLBs with a fixed camera and scale within each row](plate.png)

## Mesh and material budget

Each entry is one independently loadable binary glTF 2.0 mesh with a single
indexed triangle primitive, 16-bit indices, float positions and normals and
linear normalized RGBA8 vertex colors. One common opaque rough PBR definition;
no alpha-tested cards, double-sided rendering or texture fetches. Material values
match across files; cross-file material sharing is **not** automatic. Reuse the
chosen mesh and one material resource per instance group at integration.

| Pair | Triangles, near → far | Fewer | GLB bytes, near → far | Near size X × Y × Z (m) | Suggested proxy (m) | Mask IoU |
|---|---:|---:|---:|---|---|---:|
| Low-fork apricot | 5,636 → 784 | 86.1% | 307,652 → 19,132 | 5.722 × 4.492 × 5.215 | trunk 0.26 × 2 × 0.26 | .874 |
| River blossom | 2,442 → 506 | 79.3% | 110,380 → 18,676 | 1.457 × 1.534 × 1.254 | none; decorative | .862 |
| Fieldstone wall | 1,320 → 264 | 80.0% | 119,952 → 24,896 | 2.425 × 0.813 × 0.574 | 2.32 × 0.69 × 0.43 | .950 |
| Tied prunings | 972 → 288 | 70.4% | 36,240 → 14,316 | 1.491 × 0.335 × 0.517 | 1.16 × 0.28 × 0.41 | .935 |
| Harvest crate | 784 → 108 | 86.2% | 36,532 → 7,792 | 0.64 × 0.329 × 0.426 | 0.64 × 0.31 × 0.42 | .956 |
| **One of each** | **11,154 → 1,950** | **82.5%** | **610,756 → 84,812** | | | |

The total pack is **695,568 GLB bytes**. These figures do not include editor
imports, GPU buffers, code, documentation or the inventory. This is a geometric
budget, not an FPS or draw-call measurement. Proxies are proposed axis-aligned
boxes centred on X/Z with their bottoms at ground height. Meshes can sink up to
3.5 cm at the pivot, e.g. at the roots. Check walk clearance before placement.

For context only, counting the original orchard generator's loops in
[game/nature.gd](../../../../game/nature.gd#L162-L289) gives 12,688 near,
5,380 mid and 1,634 far triangles per original tree. The new pair is a different
form with static foliage and no middle mesh or shader-compatible wind channels.
Do not swap it directly into [the three-bucket system](../../../../game/orchard_lod.gd).
Do not apply the old tree scaling to its collision proxy twice.

## Reproduce from the repository root

```sh
d=docs/evidence/lr053-rural-assets/asset-pack
python3 -B "$d/check.py"
# Optional: inspect the software plate, with NumPy/Pillow and DejaVu fonts.
# Run on an isolated copy to avoid overwriting the evidence PNG.
python3 -B "$d/plate.py"
# Optional: where the exact Khronos gltf-validator package is available:
node "$d/validate.cjs"
```

- CPython 3.12.16: 10/10 GLBs and inventory rebuilt byte-for-byte in temporary
  storage. The stdlib checker reads the binary geometry independently of the
  source builder. It checks the container, embedded arrays, indices, opaque
  material parity, finite coordinates, unit normals, triangle area and winding,
  edge pairing, grounded bounds, LOD extents, box dimensions, checksums, per-mesh
  triangle caps and 800 KiB combined GLB budget. Three corrupted inputs
  (truncation, broken magic, out-of-range index) were rejected. This is not a
  self-intersection or gameplay collision solver.
- Node 24.24.0, Khronos glTF Validator 2.0.0-dev.3.10: all ten files reported
  0 errors, 0 warnings and 0 informational findings. No vendor code is included.
- NumPy 2.3.5 / Pillow 13.0.0: 2× supersampled orthographic software projection,
  depth-tested faces and projected contact context. Fixed scale, camera, origin
  and illumination within a row; scales differ between rows. A silhouette score
  is the shared occupied pixel count divided by the union, excluding shadows
  and labels. All five masks were unclipped. This checks one view only, not
  runtime LOD transitions. Retaining a second crown latitude and widening the
  far canopy raised the apricot score from .764 to .874. Simplifying hidden
  boards and nails took the far crate from 312 triangles to 108 (cap 225).

The plate is a geometry comparison, not an engine material guarantee. Before
any use, the integration lead must decide on final dimensions, shared material,
wind, intermediate detail, scene placement, native tests and handset acceptance.
This branch contains no such integration and makes no APK or signing claim.
