# Чашмасор · Мағоза ва Дорухона

The same two walk-in South Street shops retain their road placement, phone
destinations, traffic clearance, 2 m public doors and independent physics.
The pharmacy retains its two published GLBs and previous rendering. The
grocery update is separable: the site resolves the native grocery pair and
the previous pharmacy pair without fallbacks to missing companions.

The grocery now contains fitted wood bakery shelves, individually shaped
non breads, local pantry packets/fruit, a bulk section, scale and a bake-case
prop with dimensional dials. Proportioned new Tajik signs keep characters
readable at their actual panel aspect instead of stretching a generic
label. Distinct timber and metal finishes use localized UV variation,
micro-occlusion and fixture irradiance baked offline. No staff, sales,
inventories, crafting or cooking action is added.

| Grocery visible level | Bytes | Triangles | Draw surfaces |
| --- | ---: | ---: | ---: |
| Near, native PackedScene | 942,514 | 20,691 | 2 |
| Far, native PackedScene | 66,852 | 618 | 1 |

Grocery model files total 1,009,366 B vs 1,085,016 B prior (−7.0%). The
two matching local store-only export fixtures (unchanged pharmacy) are
3,562,220 B before / 2,757,208 B after (−22.6%), including compiled
textures and other resource packaging. The close grocery has more
individual geometry; the render surface count stays at two near and one
far. These are not measurements of Android APK or physical GPU performance.

    godot --headless --path . --script res://qa/grocery_pack_test.gd
    godot --headless --path . --fixed-fps 60 --script res://qa/storefronts_test.gd
