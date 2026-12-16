# Дӯконҳои деҳот · two original Tajik village shops

[Same-scale geometry plate](shop-plate.svg) · [Geometry, dimensions and placement](shop-proxies.json) · [Budget and checksums](shop-inventory.json)

These are fictional OROM assets for **LR-087**, not real businesses or
architectural plans. All meshes, pixel-letter geometry, colors and visual
plates were authored for this package. No fonts, seals, logos, reference
photographs, textures or third-party meshes are redistributed.

| Building | Footprint | Entrance | Near / far / optional door tris |
| --- | --- | --- | --- |
| **ХӮРОКВОРӢ** · neighborhood food shop | 6.40 × 4.60 m | Left of the wide display, 1.08 × 2.16 m | 1,476 / 720 / 72 |
| **МОЛҲОИ РӮЗГОР** · general/household goods shop | 7.80 × 5.60 m | Reversed placement, 1.16 × 2.16 m | 1,624 / 832 / 72 |

The grocery is sand-plastered with a gabled muted zinc roof, short awning,
aged timber window framing, produce crates, a small till and shelves. Its
aisle keeps the display island away from the approach. The general store
is wider and shallower-looking, with an olive plaster elevation, a muted
red mono-pitch sheet roof, full-length awning and broader counter and
folded-household-goods bin. Both signs are original modeled lettering;
the store interiors remain intentionally modest rather than supermarket-like.
The roof-off evidence panels are diagram views of the same near geometry.

## Reference decisions

- [UNICEF Tajikistan, national salt survey in Tajik, p. 31](https://www.unicef.org/tajikistan/tg/media/5856/file/IDD%20survey_TJK%202023.pdf#page=31)
  distinguishes locally used grocery stalls and shops, including Khatlon
  households. It motivates the smaller grocery and Tajik wording, not a
  trace of a documented storefront.
- [UNDP/JICA, Khatlon production chains, p. 16](https://www.undp.org/sites/g/files/zskgke326/files/2025-03/final_report_development_of_production_chains_in_khatlon_region_eng.pdf#page=16)
  describes local retail and food production. Crates, packets and counter
  fixtures are interpreted as plausible low-cost stock handling.
- [Geres and the Tajik Scientific Research Institute of the Committee for
  Construction and Architecture, rural building guide](https://www.geres.eu/en/news/guides-and-studies/how-to-build-an-energy-efficient-house-in-tajikistan/)
  and the [UN Tajikistan / OCHA housing description, p. 6](https://www.untj.org/files/Publications/DRMP/Disaster_Situation_reports/2015/Tajikistan_Earthquake_Situation_Analysis_8_Dec_2015.pdf#page=6)
  contextualize economical rural construction and adobe/covered walls.
  This package borrows that material vocabulary only: the shop dimensions,
  architrave, painted signs, corrugation and internal plans are original
  artistic choices, not field measurements or engineering instruction.

## J1 handoff and native acceptance still required

Meters; right-handed GLB coordinates, **+Y up, +Z frontage, Y=0 at ground
and origin centered on the outer wall footprint**. Near and far GLBs
share the same transform, entrances and proxy anchors; authored extrema
differ by at most 6 cm per verified bound. Use one shell LOD at a time
and reuse the split proxy boxes, not mesh-based blocking across an
opening. The optional independent door leaf has its pivot at the local
origin; its positive X span reaches the latch. Use the exact hinge from
the JSON. In an unmirrored model, nominal Y = -90° opens the leaf toward
+Z. The bundled plate shows shells with leaves omitted.

Both sets include a 120 mm grade rise, 1.42 m wide 1.60 m ramp, 1.66 ×
1.62 m landing, a straight 0.90 m proxy strip, and a 1.50 m proxy turning
square. The 0.90 m witness is a static centerline and **nominal fully
open pose** calculation only. Grocery reserves just +9 mm and general
+49 mm over the radius in that pose: **hold grocery placement until
actual swing and your measured controller/tolerance are accepted**.
Test the entire leaf sweep, hinge trim, camera and NPC body clearance,
entry from both directions, terrain fit, edge/wet slip and lighting in
Godot. No structural/accessibility certification. No runtime import,
navigation, FPS, physical Galaxy A35 or blend-in claim. Keep site
placement/integration with J1; no maps, scenes or release changes here.

Far LOD keeps sign glyphs, entrance shape, door anchoring and coarse
fixtures but omits most roof ribs, stock props and trim. The combined
shell total falls from 3,100 to 1,552 triangles (49.9% reduction),
excluding two separately instanced 72-triangle leaves. Each GLB has one
opaque rough vertex-color primitive and no texture resource or external
link. Treat this as an asset budget, not measured frame performance.

## Replay

Requires Python 3.10+ with the standard library. Run
`python3 -B verify_shops.py` here for byte-for-byte reconstruction of
all nine generated files, GLB container/accessor/bounds/normal/winding
checks, relative LOD budgets, the PNG-free SVG plate syntax and static
collision/door/ramp witnesses. To build in a separate directory, run
`python3 -I -B build_shops.py --output-dir ./replay`. Exact SHA-256 hashes
and bounds for all six GLBs are in the inventory.
