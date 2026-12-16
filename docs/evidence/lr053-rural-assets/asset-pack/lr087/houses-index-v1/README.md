# LR‑093/094 · Ҳавлиҳои Панҷ / exact indexed compounds

An optional, isolated **stock-source** mobile asset variant for three fictional
courtyards in [the original CC0 kit](../houses/README.md). No game, world,
physics code, workflow, signing or release is changed. **Not a placement
approval.** If a later reviewed entrance variant is selected, use that
variant, not this geometry. Never overlay these files on modified houses.

## What changed

Six unindexed GLBs become indexed GLBs, with one local uint16 index stream
per primitive. Keys are whole byte strings: three float32 positions, three
float32 normals, and normalized RGBA8. No cross-node sharing, coordinate
quantization, recomputed shading, texture, reorder, material pass, extra
draw primitive or extension. The triangle stream expands to the original
20,304 corners byte for byte, preserving winding, split normals, colors
and even signed zeros. POSITION accessor limits now come from the actual
float32 vertices. The original [inventory](../houses/inventory.json) is
read-only. [Index](index.json) binds the six derivative hashes, parent Git
blob IDs and [overhead contract](overhead.json).

| Three compounds, one copy per tier | Stock | Indexed |
| --- | ---: | ---: |
| Near vertices | 15,408 | 11,081 |
| Far vertices | 4,896 | 3,371 |
| Near GLB bytes | 439,628 | 351,128 |
| Far GLB bytes | 139,996 | 107,668 |
| Binary payload incl. indices | 568,512 B | 445,264 B |
| All six GLB files | 579,624 B | 458,796 B |
| Near / far triangles | 5,136 / 1,632 | 5,136 / 1,632 |
| Near / far primitives | 11 / 3 | 11 / 3 |

This saves 120,828 GLB bytes (20.85%) and 5,852 vertex records (28.82%).
An idealized post-transform LRU cache, reset at every primitive, misses
14,862 times at 16 entries or 14,710 at 32, versus 20,304 distinct input
indices before. **Not** measured Android memory, frame time, or GPU traffic.
A native importer may already index or reorder streams. These are asset
catalog totals, not simultaneous instances. The separate collision document
and added physics work are not included in the GLB savings.

## Cross-package collision correction

The same omission found at the shop and visitor canopies occurs above the
three stock house porches. The original 114 proxies across the three kits
do not stop the four upright jumps in the reported porch positions. With
the [reference player](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/game/player.gd)
and [60 Hz settings](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/project.godot),
the modeled free capsule top reaches 2.690 m above a level porch. An exact
sphere-vs-box head test now reaches the beam or porch underside on ascent:

| Local witness X, Z (m) | First head limit Y | First tick beyond limit |
| --- | ---: | ---: |
| Gil, 0 / 0.375 | 2.180 m | 6 |
| Bogh, −2.125 / 0.045 | 2.131 m | 5 |
| Bogh, 2.125 / 0.045 | 2.180 m | 6 |
| Du hujra, 1.66 / −0.665 | 2.138 m | 5 |

For J1: use one rigid, unmirrored compound-local transform, in metres.
Append the exact overhead boxes once to the active local static body.
Each box references a complete 12-triangle closed cuboid in the near
compound primitive. The broad roof slab also matches the far primitive.
The lowest new surface is at Y=2.130 m, 230 mm above the 1.90 m static
walking test, with each yard gate clear. No single broad invisible box
fills gaps below beams or around grape frames. Preserve the original
entrance, partition, gate and movable leaf logic and all existing proxies.

Exact collision comes with an explicit **cost**: 12 new boxes for Gil,
36 for Bogh and 32 for Du hujra, including the two shade trellises,
five lintels and near-only rafter detail. Keep the near tier ready before
interaction, access or uncertain occupancy. Do not use far geometry for
contacts: its cosmetic trellis and trim differ. No shape swap on LOD change,
and no duplicated bodies. Profile the added bodies at placement; a later
simplified version needs its own swept-contact proof. Do not enable an
unverified collision/visual pair or silently disable jumping.

No solution is claimed for the separate 70 mm threshold, near-only low
facade trim, detached-room inward direction, traversal, door animation,
navigation, occupancy transitions, cameras, physics margins, or A35
performance. The original open-door pose remains static. An entrance
correction requires new geometry pins, fresh triangle references and
replay before combining the packages. Rollback is the frozen stock pair
with its **existing holds**, not permission to place it.

## Verification

Under the sibling path shown here at immutable parent
[`ec2a1e2`](https://github.com/Khayom1/orom-game/commit/ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3),
run:

```sh
python3 -I -B verify.py
# Optional: additionally pin the historical player and project.
python3 -I -B verify.py --motion-root /path/to/1cefb799-checkout
# Rebuild into an absent destination, never over the source.
python3 -I -B optimize.py --output /tmp/orom-index-fresh
# Independent Blender import parity (optional, tested with 4.3.2).
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python import_check.py
```

Python 3.10+ stdlib replay: six binary matches, two exact documents and
57 refusal controls (altered attributes, winding/index, node/material,
LOD, and modified or missing collision records). Blender imported 12/12
GLBs with merging disabled: matching names, world transforms, polygon
counts, all corner colors and positions, maximum normal component delta
5.96 × 10⁻⁸. This is a desktop import comparison, not a game run.
