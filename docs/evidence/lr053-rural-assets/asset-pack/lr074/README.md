# Ground studies · LR-074

[Eight material sets and all hashes](../../../../../assets/rural/reference_pack_lr053/lr074/inventory.json)
· [Procedural source](surfaces.py) · [Checks](verify.py) · [CPU preview](proof.py)

Eight separate **256 × 256** repeat tiles, each with sRGB albedo (RGB8), a
linear tangent-space normal (RGB8, OpenGL +Y) and linear roughness (L8).
No baked sun or shadows in the albedo, hidden alpha, mesh, collision, scene,
runtime shader, engine import settings or native test work. The source base
is [PR #64 at bdf0be4](https://github.com/Khayom1/orom-game/commit/bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c).
This contact sheet is an offline diagnostic, **not** a game capture.

![CPU-lit near view, filtered two-by-two repeat and raw channels for eight ground materials](plate.jpg)

The large patch uses a common side light and a deliberately simple glint.
The small upper-right inset averages a 2 × 2 repeat of that lit patch in
linear light to 64² samples before display, not an engine mip test. Read
each row at its proposed extent, not as a fixed physical scale.

## Measured PNG sizes and placement hints

All three map columns, the sum and the individual file sizes are **bytes**.
The last column is the mean roughness in [0,1] for a possible flat far
material. A scalar cannot preserve the wet/dry contrast of canal silt.

| Pattern | Repeat, m | Albedo | Normal | Roughness | Total | Far roughness |
|---|---:|---:|---:|---:|---:|---:|
| Orchard loam | 1.6 | 107,767 | 119,948 | 37,745 | 265,460 | .808 |
| Dry terrace clay | 1.6 | 114,810 | 103,210 | 34,531 | 252,551 | .843 |
| River gravel | 1.6 | 113,956 | 118,730 | 38,916 | 271,602 | .721 |
| Split fieldstone | 2.0 | 103,291 | 99,188 | 35,951 | 238,430 | .721 |
| Canal silt | 1.6 | 91,023 | 59,479 | 35,059 | 185,561 | .482 |
| Straw verge | 1.6 | 151,720 | 114,525 | 34,332 | 300,577 | .877 |
| Cart lane | 3.2 | 100,732 | 92,065 | 35,035 | 227,832 | .808 |
| Fine bank sand | 1.6 | 91,780 | 77,528 | 33,445 | 202,753 | .874 |

24 unique, external PNGs: **1,944,766 bytes**. No embedded copies.
The 2 MiB PNG budget excludes the inventory, source, this page and the
380,715-byte JPEG proof. The largest set is below the 320 KiB per-set cap.

- Use opaque nonmetallic materials. Repeat both UV axes, keep the same UV
  scale and phase for each triplet, enable mip filtering and preserve
  [Godot's +Y normal convention](https://docs.godotengine.org/en/4.5/tutorials/3d/standard_material_3d.html).
  Interpret roughness in the red channel as data, not sRGB. Start with unit
  normal strength and review highlights at grazing angles.
- Use U across the cart lane, V along it. The centre lines are approximately
  1.31 m apart at nominal scale. These patterns do not define friction,
  wheel contacts, wetness state, terrain relief or collision.
- Vary phase across separate patches, not across an unbroken surface.
  Strong repeating features, especially clay cracks and silt pools, need
  inspection over long sightlines. Recheck seams **after** compression and
  mip generation. Do not replace or remove earlier surface art on this evidence.

## Mobile import options, not measured GPU allocations

These are block payloads, **not** PNG sizes, device profiling, actual encoded
files or guaranteed Godot defaults. Using the [Khronos block format definitions](https://registry.khronos.org/VulkanSC/specs/1.0-extensions/man/html/VkFormat.html),
each 4 × 4 block costs 8 bytes for ETC2 RGB8 albedo, 16 for EAC RG11
normal XY (reconstruct +Z), and 8 for EAC R11 roughness. The uncompressed
source maps remain reusable even if the target uses a different codec.

| Full mip chain | Per set | Eight sets |
|---|---:|---:|
| Three maps, ETC2 + EAC + EAC | 174,816 B | 1,398,528 B |
| Albedo only, ETC2; scalar roughness and flat normal | 43,704 B | 349,632 B |

Nine levels (256 down to 1) use 5,463 blocks per map, including complete
blocks at 2 and 1. The far option saves 75% of block payload **only if** the
other maps are not resident. Drawing a simpler material while retaining the
near maps does not free that memory. Measure export, resident memory, specular
aliasing, mip quality and actual handoff on the device before selecting it.

Prefer separate repeating textures or, if supported by integration, arrays.
A hypothetical 4 × 2 layout per channel yields 1,024 × 512 without gutters:
43,693 blocks × 32 = 1,398,176 B for all three atlases, almost no saving,
and neighboring tiles bleed. Four texels of wrapped padding on each side
raise the layout to 1,056 × 528: 46,501 blocks × 32 = 1,488,032 B, yet do
not protect low mips by themselves. For these estimates halve both dimensions
with floor to a minimum of 1, summing ceil(width/4) × ceil(height/4) at
every level. No atlas was installed or batching improvement assumed.

## Verification

From the repository root, CPython 3.12.16, NumPy 2.3.5, SciPy 1.17.0,
Pillow 13.0.0; the optional JPEG plate also uses system DejaVu fonts:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr074
python3 -B "$d/verify.py"
stage=$(mktemp -d)
python3 -B "$d/surfaces.py" "$stage"
python3 -B "$d/proof.py" "$stage/review.jpg"
```

The checker rebuilt the 24 PNGs and inventory byte-for-byte in a fresh
directory and rejected three negative controls (flat map, deliberate border
step and invalid normal). Maximum decoded unit-normal length error: .005969;
all Z components positive. Different library/codec versions may change bytes.

Noise is periodic, nearest-cell queries use a torus, scattered marks cross
edges by modular indexing, and normal derivatives wrap. For each map and
axis, the checker divides the mean absolute step across the wrap by the
mean step between adjoining interior texels. Sample centres on opposite
sides are adjacent, not identical. The 48 ratios were **.5484–1.2602**,
below the 1.5 upper gate. The canal tile first placed a busy roughness
transition on its border (~1.78×). Moving all three maps' origin by one
eighth of the period put its maximum ratio at 1.0634 without repainting
or blurring the seam. This statistic catches strong discontinuities, not
every local artifact or noticeable repetition.

## Origin

Original J2 procedural artwork for the fictional OROM district, using the
[regional reference notes](../../references/README.md) for the warm floodplain
gravel and orchard palette. The patterned ridges, mineral fractures, wheel
spacing and soil colors are art direction, not a geological survey. No
external images, scans, geographic tiles or sampled materials were used.
These new visual patterns follow the [rural art dedication](../../../../../assets/rural/LICENSE.txt)
(CC0 1.0 to the extent applicable). Code retains the repository code
license. No license change to any existing or third-party PBR image.
