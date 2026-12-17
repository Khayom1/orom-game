# Чашмасор · Мағоза ва Дорухона

Two distinct walk-in South Street storefronts. Their public entrance faces local +Z; rotate by π at the Chashmasor placements in the rural layout. StorefrontSite.new("grocery") and StorefrontSite.new("pharmacy") instantiate the respective walkable models. The cream and terracotta grocery has a fluted cloth awning, hipped roof, produce bins and bread. The green and white pharmacy has a projecting cornice, green leaf identity, round planters, bottle displays and labeled cabinets. Lettering and packages are fictional, with no brands or specific treatments. No sales, services, pharmacy staff or inventory logic are implied.

The customer route runs down the central aisle through an open 2 m doorway into the public room, then across the front of the counter. The single 16 mm terrace is independent of the visual detail level; flat street grade is required. No moving doors or high-poly mesh collision. Public, non-transactional models only.

| Store | Close model | Distant model |
| --- | ---: | ---: |
| Grocery | 981,584 B · 10,162 triangles | 103,432 B · 482 triangles |
| Pharmacy | 964,240 B · 10,080 triangles | 93,908 B · 348 triangles |

Per shop, the close scene has one opaque indexed surface plus one glazing surface with one embedded 1024² JPEG atlas. The optical scene has one opaque surface and one 512² atlas. At 33 m request the close model in the background, keeping the optical shell visible until ready; release the close model beyond 42 m. Camera and observer positions are both considered. Static shape collision, roof and floor queries do not depend on successful streaming.

With Godot 4.6.3 and normal project imports, run:

    godot --headless --path . --fixed-fps 60 --script res://qa/storefronts_test.gd

The fixture uses the stock Player at the two placed elevations to verify customer entry, lateral walking, exiting, both speeds and offsets, counter/window/planter/shelf stops, terrain queries, roof coverage, camera LOD and hysteresis. The separate full game replay is the relevant proof of placement. These measurements are not Android device or FPS tests.

## Offline model source

Copy `tools/chashmasor_storefronts/build.py` into an empty work folder before running it. The generator places all four models under `assets/storefronts` relative to its own file. It uses Python 3, NumPy, Pillow and DejaVu Sans/Serif Bold. Rebuild and compare the GLBs in that work folder; the Godot project uses the already committed models.
