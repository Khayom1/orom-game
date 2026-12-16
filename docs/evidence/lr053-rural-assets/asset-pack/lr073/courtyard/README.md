# Дар ҳавлӣ · A courtyard afternoon

[Eight original prop pairs](../../../../../../assets/rural/reference_pack_lr053/lr073/courtyard/) · [Bounds and hashes](../../../../../../assets/rural/reference_pack_lr053/lr073/courtyard/inventory.json) · [Generator](make_courtyard.py) · [Verification](verify_courtyard.py)

LR-073, courtyard half. Built on #64 `bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c`.
Each row is one static design with separate near and far GLBs. The two bowls
together count as **one** design. The low four-legged tea table is not the
three-legged sorting stool; the teapot is not the storage jar. No existing
model, scene, character, inventory or runtime system is changed.

![Tajik labels, near and far renders, triangle counts, scale bars and silhouette comparisons for eight props](plate.png)

## Measured geometry

| Prop | Triangles near → far | GLB bytes near → far | Near X × Y × Z, metres | Min. IoU |
|---|---:|---:|---|---:|
| Чойник · teapot | 2,680 → 318 | 64,292 → 10,316 | .311 × .169 × .184 | .935 |
| Пиёла · tea bowls | 2,340 → 420 | 61,160 → 14,684 | .244 × .053 × .150 | .960 |
| Нон · flatbread | 3,020 → 276 | 73,352 → 9,720 | .276 × .042 × .276 | .956 |
| Миз · low table | 2,780 → 292 | 100,320 → 16,276 | .902 × .266 × .902 | .969 |
| Сандуқ · chest | 936 → 160 | 66,288 → 15,476 | .927 × .440 × .484 | .998 |
| Кӯрпача · folded pad | 2,376 → 240 | 48,824 → 6,064 | .935 × .196 × .460 | .984 |
| Доира · frame drum | 2,204 → 276 | 74,496 → 9,712 | .444 × .433 × .189 | .982 |
| Тоқӣ · cap | 2,684 → 332 | 65,236 → 11,464 | .192 × .083 × .192 | .967 |
| **One each** | **19,020 → 2,314** | **553,968 → 93,712** | | |

The far set removes 87.8% of triangles and 83.1% of file bytes. All 16 GLBs
total 647,680 bytes, not counting inventory or documentation. The near set has
15,392 vertices and the far set 2,539. Each file contains one 16-bit indexed
primitive with the same opaque rough material definition and normalized linear
RGBA8 vertex colors. No textures, UV maps, transparency or external buffers.
This measures authored assets, not imported memory, batching, draw count or FPS.

The first plate pass made the far cap read as a plain red dome and the bread
as an unmarked disc. The final distance versions preserve radial color rhythm
on the cap and contrast in the bread's recessed stamp. The simplified teaware
and pad still lose fine ornament. Set swaps by projected size and check the
pattern change in motion rather than treating outline overlap as a color test.

## Setting and authorship

The following references informed subject selection only. The mesh profiles,
loop handle and spout, reliefs, motifs, stamp, colors and dimensions are new
procedural artwork for OROM. No source photograph, scan, traced motif, model,
texture or font file is bundled. This is a fictional grouping, not a replica,
a claim of household ownership or a prescribed regional costume. The mesh art
follows the [rural artwork terms](../../../../../../assets/rural/LICENSE.txt)
([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) where applicable).
The scripts follow the repository code terms.

- [ECO Heritage: Tajikistan, pp. 76–77](https://www.mfa.tj/uploads/main/2021/06/Tajikistan.pdf#page=76)
  and [University of Illinois, tea culture](https://www.salaam.illinois.edu/resources/coffee-and-tea/central-asia-and-afghanistan)
  give the round bread and tea-service context. The impressed centre, lobed rim,
  contrasting glaze bands and two different fill states are design choices.
- [Isfara woodwork](https://eurasianet.org/tajikistans-kandakori-a-millennial-craft-keeps-going-strong)
  informs the short table with moulded edge and the decorated chest.
  [Borisova and Torno](https://doi.org/10.1177/18793665241256969) discuss
  wooden chests and cotton pads in Tajik households. The paired lozenges,
  raised stars and three folded layers are invented for these models.
- [Smithsonian Folkways, instrument glossary](https://folkways-media.si.edu/docs/folkways/artwork/SFW40521.pdf#page=20)
  and the [Music Office instrument guide](https://www2.lcsd.gov.hk/en/mo/activities/communityprogrammes/roving_exhibition_c-asia.html)
  inform the round drum, rim fittings and approximate scale. The discs are
  symbolic, not a functioning or acoustically modelled assembly.
- [Tajik embroidery, ICH Courier](https://ichcourier.unesco-ichcap.org/board.es?act=view&bid=A102&list_no=268&mid=a10501000000)
  gives the cap context. A teal, madder red, cream, ochre and dark blue palette
  relates the textile, chest and teaware. These are artist-selected colors,
  not measured pigments or attributed historic patterns.

## Placement notes for review

- +Y up, units in metres, local support plane Y = 0. Load **one** tier.
  The tea set and upright bread belong on a clean raised surface, not bare
  ground. For the unscaled table at the origin, try the pot at
  (−.11, .266, −.135), bowls at (−.125, .266, .115) and bread at
  (.17, .266, .01), all unrotated. Check actual lighting and clearance.
- Display the drum with its back resting against a support, membrane facing
  +Z; it is tilted, not self-balancing. The cap is a static tabletop item,
  not a wearable. The cotton pad is shown folded, not as a sitting surface.
  The spout is sealed, tea is opaque and the chest is closed.
- Optional box hints are for the core of the table and chest only. They
  deliberately omit trim, handles, overhangs and leg gaps. The other six
  designs have no player-collision suggestion. No collider is installed.
  Joints and stacked layers intersect intentionally. Shell checks do not
  guarantee physical stability or eliminate all intersections.

## Reproduce from repository root

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr073/courtyard
python3 -B "$d/verify_courtyard.py"
# Optional six-view inspection and plate in a new temp folder:
out=$(mktemp -d)
python3 -B "$d/verify_courtyard.py" --plate "$out/plate.png"
cmp "$out/plate.png" "$d/plate.png"
```

The first command uses the standard library, the parent pack's binary GLB
checker and its LR-061 per-shell volume check. CPython 3.12.16 rebuilt the
16 GLBs and inventory byte-for-byte. Checks include embedded buffer structure,
indices, finite coordinates, unit normals, winding, paired edges, positive
shell volumes, support count, extents, identities and tier budgets. A separate
Khronos glTF Validator 2.0.0-dev.3.10 pass returned zero errors, warnings,
infos or hints on all 16 files.

The second command also needs NumPy, Pillow and DejaVu fonts (tested with
NumPy 2.3.5 and Pillow 13.0.0). It uses the parent software rasterizer,
not Godot. Six cameras inspect each pair at matching scale and lighting.
The table gives the lowest intersection-over-union of filled silhouette masks
per pair, excluding projected shadows. All 48 paired views were unclipped.
The software comparison does not substitute for on-device testing.
