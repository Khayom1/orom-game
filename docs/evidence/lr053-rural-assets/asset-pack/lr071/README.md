# LR-071 · Three Panj visual alternatives

**Review-only original assets, on [PR #64](https://github.com/Khayom1/orom-game/pull/64) at `bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c`.** These are alternatives, not replacements. No change to the accepted meshes, shared material/import settings, scene, terrain, spawn logic, or JARVIS 1 work.

[Asset files](../../../../../assets/rural/reference_pack_lr053/lr071) · [Pinned geometry, bytes and camera measurements](inventory.json) · [Generator](build_visual.py) · [Comparison](compare_visual.py) · [Isolated Godot import check](verify_import.gd)

| Alternative | Visual change | Near → far triangles | Near → far GLB bytes | Lowest six-view LOD overlap, #64 → alternative |
|---|---|---:|---:|---:|
| [Ҷуворимакка / maize](maize_archleaf_six_views.png) | Leaning mature stalk, alternating leaf heights and twist, air between the lower leaves, one readable husk, open tassel. Texture-free far tier retains the exact leaf stations and uses two small crossed faces per tassel branch. | 494 → 174 | 47,420 → 11,780 | .841 → .883 |
| [Сангҳои канори роҳ / alluvial verge](verge_alluvium_six_views.png) | Six stones follow a broken, two-depth outline, with a change of crown height, partly buried pebbles and muted grain instead of three aligned cylinders. Near/far use the same underlying profiles. | 480 → 216 | 55,916 → 18,684 | .925 → .924 |
| [Кӯза / red-slip jar](jar_redslip_six_views.png) | Short asymmetric shoulder, one open thumb-loop, visible inner wall and low-saturation slip at the neck and shoulder. The gallery compares it with the older, differently decorated two-handled silhouette; retain that original. | 1,216 → 414 | 51,532 → 15,548 | .944 → .950 |
| **New alternatives** | **One mesh and one material per GLB.** | **2,190 → 804** | **154,868 → 46,012** | — |

The atlas is 128×64 px, 7,160 source bytes; all three near GLBs embed it as opaque sRGB base color. Far has no texture cost from this atlas. The one-atlas source design does not imply shared GPU allocations after import: the image is embedded three times. No alpha blending, normal map, emissive or metalness. The glTF sampler uses bilinear filtering without mipmaps to avoid bleeding between atlas cells. At real handheld viewing distances, check aliasing and the actual LOD switch before adopting these assets. This is not a delta against #64's overall performance: some smaller old files are cheaper than these alternatives.

## Art direction for a fictional lower-Panj settlement

- **Scale and use:** one mature maize is 2.00 m tall; group it in a cultivated irrigated strip, not the active bare gravel channel. The alluvial cluster is 1.69 m wide and 0.50 m tall; use it in broken runs at the boundary of a stable field path, not as a paved curb. The jar is 0.42 m tall, useful as a doorstep or covered courtyard accent; don't tile it in rows. These are authored dimensions in meters, not surveyed objects. Bottom pivots are at y=0. No collision, placement, or interactions are included.
- **Color and material:** make dust and roughness the common denominator. Olive leaf `#657945`, muted midrib `#819253`, waxed stalk `#728349`, husk `#A49961` and ochre tassel `#A38349` read as different plant tissue, not one green. Gravel `#8C8775` stays lower saturation than fired clay `#AD7454`; apply darker slip `#915238` only around the vessel shoulder/rim. Colors are authored targets, not color measurements from a photo.
- **Seasonal guardrail:** spring can lift foliage modestly against damp dusty sand; leave red slip constant and darken a few stone bases locally rather than recoloring all rocks. In late summer, show green centers and drying husk together on selected living mature plants. In autumn, group straw and stubble in the field, and don't mix blossom, mature green maize and stubble as one contiguous crop at the same time without a deliberate planting-history reason. For dormancy, use sparse brown stems with quieter gray-beige stone; avoid blue-purple fog as a material tint. These are placement recommendations only; seasonal variants are not counted here.
- **Regional references, not copied:** the Tajikistan Agency of Land Reclamation and Irrigation's [Pyanj basin examination, §§169 and 227](https://www.adb.org/sites/default/files/project-documents/47181/47181-002-iee-en.pdf) documents loess hills, gravel channels and maize in the irrigation command area. The [National Museum of Tajikistan ceramics collection](https://osorkhonaimilliidip.tj/en/collections/ceramics/) supports the local clay craft context. The [Tajik craft inventory hosted by UNESCO ICHCAP](https://archive.unesco-ichcap.org/kor/ek/sub2017_6/pdf_down/5.%20TRADITIONAL%20FOLK%20CRAFTS/21.%20Pottery%20making%26Miniature%20painting.pdf#page=2) documents red-loam slipping. The handle curve, stipple and bands are newly invented, not a reproduction of a museum object or a claim of Panj-specific vessel typology. No photos or externally sourced geometry, fonts, or textures are shipped.
- **License:** newly authored mesh, paint and texture artwork follows the [OROM rural-art dedication](../../../../../assets/rural/LICENSE.txt) (CC0 1.0 where applicable). Generator and verification code retain the repository code license. Linked reference documents retain their own rights. DejaVu system fonts are used to render evidence labels and not vendored.

## Reproduce and review

At the repository root, set the paths below. Keep an immutable #64 worktree or export its six exact comparison GLBs to `/tmp/orom-lr071-base` with the original basenames. The comparison refuses a baseline that fails its pinned Git blob hash.

```sh
docs=docs/evidence/lr053-rural-assets/asset-pack/lr071
pack=/tmp/orom-lr071-rebuild
PYTHONDONTWRITEBYTECODE=1 python "$docs/build_visual.py" "$pack"
PYTHONDONTWRITEBYTECODE=1 python "$docs/compare_visual.py" "$pack" /tmp/orom-lr071-base /tmp/orom-lr071-renders
```

`compare_visual.py` needs Python 3.10+, NumPy, Pillow and DejaVu Sans/Serif/Mono on Debian's usual fonts path. It reports 72 software-rendered images: 3 forms × 6 azimuths × (#64/candidate × near/far), with the same frame, elevation and lighting within each row. Candidate gates check finite unit normals, UV bounds, legal indexes, nonzero triangle areas, ground placement, no crop, far tier ≤45% of near triangle count, per-asset byte caps and silhouette IoU ≥0.72. IoU checks LOD continuity only, not authenticity, texture contrast or a device FPS claim.

The author visually inspected the six-view plates and ran Khronos glTF Validator `2.0.0-dev.3.10` on all six new files: zero errors, warnings, infos and hints. Review at normal phone zoom: make sure the narrow maize leaf tips and tassel don't flicker, neither jar mouth nor handle fills in, and stones don't become a continuous wall. A clean rebuild matched all six GLBs, the source atlas, all three plates and the inventory byte-for-byte. A throwaway Godot 4.8 headless GLTFDocument project imported 6/6 assets, each with a single mesh surface, ground pivot, and the correct tier's texture presence. That verifies scene generation and material assignment only, not the project's target engine or shared native tests. No engine integration, physical handset test, Android build, lighting validation, collision or release has been claimed.

