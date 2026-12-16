# Rural police reception — fictional public office

Original OROM LR‑087 asset for a fictional village. The exterior has warm lime/earthen-plaster colors, a low rough-stone course, timber posts and deep eaves. Its simple metal roof, shallow porch, wooden benches and two-height welcome counter are original game design choices, not claims about any real police building. No name, address, crest, security feature, back-room layout or real institution is reproduced. The backdrop inside ends the modeled public reception. Hand-built Cyrillic glyphs form the signs **МИЛИТСИЯ** (police) and **ҚАБУЛГОҲ** (reception); there are no font files or external materials.

### References and provenance

- E. Fodde, [Traditional Earthen Building Techniques in Central Asia](https://researchportal.bath.ac.uk/en/publications/traditional-earthen-building-techniques-in-central-asia/), *International Journal of Architectural Heritage* 3(2), 2009, pp. 145–168, DOI 10.1080/15583050802279081. Author's field report on earthen materials and a public vernacular illustration of a rough-plaster exterior, raised stone foundation and porch in the upper Zerafshan. Used only to inform the general material vocabulary. No photograph, texture, plan or elevation was copied.
- E. Fodde, K. Watanabe and Y. Fujii, [Learning from vernacular wisdom: Mud brick construction in Tajikistan](https://researchportal.bath.ac.uk/en/publications/learning-from-vernacular-wisdom-mud-brick-construction-in-tajikist/), NOCMAT 2009. Research context for earthen wall finishes; it does not document a police facility.
- All geometry, sign shapes, software-rendered pixels and embedded color factors are original for OROM. Do not attribute the fictional institutional design to the authors or the communities cited.

### Use and placement

Import either GLB at scale 1:1: metres, +Y up, +Z the front entrance, building center origin, Y=0 at approach grade. Near and far are transform- and silhouette-bound at the same origin. Shell: 8.64 m wide × 6.18 m deep. Roof top 4.046 m. Full envelope including eaves and ramp: x ±4.64 m, z −3.58 to +7.92 m. Visitor threshold rises 0.24 m: 1.72 m clear approach width, a 3.24 m sloping run (7.41%), 1.56 m level landing before the facade, 1.387 m conservative static clear door width and 1.99 m opening height. The far mesh intentionally shades/closes the visual aperture and **must not** provide collision. Retain the separate near collision proxies and anchors in `placement.json`; static proxies are handoff data, not implemented Godot collision. The public reception has a bench, a lowered visitor counter and a clear abstract 1.5 m turn disc. No accessibility certification is implied. Align the approach grade to the entrance ramp's low point; leave the front apron unobstructed and verify player clearance, slopes and LOD changes natively. No placement, runtime, navigation, animation, NPC behavior, APK, or device performance work is claimed.

### Budgets and proof

| Model | Triangles | Indexed vertices | Material primitives | File bytes |
| --- | ---: | ---: | ---: | ---: |
| Near | 2,352 | 4,379 | 17 | 132,608 |
| Far | 580 | 1,013 | 11 | 36,556 |

Far cuts 75.34% of triangles. Textureless opaque materials may be shared by their named color factors. The provisional LOD distance of 22–32 m must be checked against native visibility and mobile measurements. In the plate: near exterior (top left), far exterior (top right), visitor-only source cutaway (bottom left), front/sign witness (bottom right). Exterior panels are depth-buffered software rasterizations of the decoded delivered GLBs, not image-generator mockups.

Reproduce deterministically offline with `node build.cjs /tmp/orom-public-office`; no dependencies or network. `validation.json` is generated, checks embedded GLB structure, accessor ranges, normals/winding, LOD extents, budgets, all 315 proxy path points and the visitor turn disk. `materials.json` records the reusable color palette.
