# Western Orchard same-source artwork
The separate active WesternOrchardAndWindbreak layer now uses the same
CC0 Poly Haven source-model geometry and exact shared photo atlas. Original
placed stem transforms, scale/height factors, clearance records, tree
collision registry and 108m far switch remain. West-specific geometry
adaptation matches the different inherited lower stem axis (0,-.19,0) to
(.11,2.16,.13) and taper. Dense actual geometry is promoted by the same
global max-two-stem controller, not another independent budget. The
original visual collision tests and trunk-only geometry stay in force.

| Form | Actual max radii close / medium / far (m) | Original envelope | Narrowest measured lower bark vs collision core (m) |
|---|---:|---:|---:|
| Shelter | 1.287 / 1.514 / 1.525 | 1.60 | 0.16268 vs 0.15 |
| Orchard | 2.998 / 3.264 / 3.259 | 3.35 | 0.20529 vs 0.18 |

492/492 real native geometry checks incl 480 lower-stem ray intersections,
medium count and same-source far triangles. The actual lower contact cap
is unchanged (1.55 / 1.25m). Upper branches and leaves are never collision.
Medium 255 / 403 triangles, far four triangles. Near 39,197 / 41,760
triangles, globally capped to actual near distance and two models in view.
The small dedicated far portrait atlas is 512x512, baked from the new
actual West medium meshes. No duplicate close/medium photograph textures.

Offline regenerate after core source mesh input generation:
python tools/foliage_photo/anatomy/adapt_west.py /path/project
then Godot pack_west.gd and native displayed bake_west_far.gd using the same
source tree textures. Test qa/yozgand_west_real_anatomy.gd.
