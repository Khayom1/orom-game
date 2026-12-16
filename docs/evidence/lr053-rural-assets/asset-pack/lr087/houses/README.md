# LR-087 · Ҳавлиҳои Панҷ / fictional low-valley homes

![Near, far, and roof-cut views of the three original compounds](courtyards.webp)

Three original fictional compounds for OROM. No real address, resident, layout,
image or game-world placement is represented.

| Compound | Layout | Lot m (X × Z) | Near → far triangles | Clear-route samples |
| --- | --- | ---: | ---: | ---: |
| Ҳавлии сафед | Limewashed single room, timber айвон, yard дарвоза and low тапчан | 9.0 × 10.2 | 1,010 → 366 | 516 |
| Ҳавлии боғ | Two rooms with independent courtyard entries, continuous айвон, grape frame and beds | 11.6 × 12.4 | 2,050 → 594 | 1,227 |
| Ду ҳуҷра, як ҳавлӣ | Ochre main house, detached pale side room turned +90° about Y, shaded seating | 13.5 × 13.8 | 2,076 → 672 | 1,323 |

Three yard gates and five room openings, all visibly open in both tiers.
One shared rough vertex-color material, no textures. Near GLBs separate
named open-leaf meshes; far GLBs are each one primitive. There are no
animated or functional doors. Tajik metadata labels name fictional spaces,
not street addresses; private dwellings have no official or store signs.

## References and interpretation

- [Gaia Architects' field report for Norges Naturvernforbund, §5.11 and §6.62](https://naturvernforbundet.no/content/uploads/2022/05/MEDIA_FILE_ID_885__REPORT-ENERGY-EFFICIENT-BUILDING-METHODS-FOR-TAJIKISTAN-0309.pdf):
  earthen walls and gabled roofs around Dushanbe and southward differ from
  flat clay roofs documented especially in high valleys. For this fictional
  lower-valley set, the gables inform the silhouette, while colors and
  dimensions are artistic choices rather than construction advice.
- [Karasik et al., original Khatlon and Rasht rural household field study](https://doi.org/10.1371/journal.pone.0204428):
  informs clustered rooms, home gardens, the low тапчан and кӯрпача. This
  was a sample, not a universal prescription for Tajik households.
- [GERES and Tajik construction research institute rural housing guide](https://www.geres.eu/en/news/guides-and-studies/how-to-build-an-energy-efficient-house-in-tajikistan/):
  informs attention to regional variation and local materials. No building
  drawing, photo, texture, motif, scan or font file was redistributed.
  All authored assets use [CC0-1.0](LICENSE.txt).

## Integration handoff

Metres, +Y up, +Z yard entrance and X/Z footprint centre. Indoor and
porch finish at Y=0; the yard finish is deliberately 0.07 m lower.
The detached room faces +X (its local +Z rotated +90° about compound Y).
Near/far transforms and modeled bounds are equal. Don't instantiate two
tiers together. [Inventory](inventory.json) includes hinge points,
1.66 m gates and 1.04 × 2.16 m room openings, local boxes and continuous
gate-to-room polylines. Change door collision with door motion in J1,
rather than reusing the shown-open leaf box for all poses.

Clearance is a static 0.32 m radius and 1.90 m height witness sampled at
20 mm or less, including shown-open door boxes. This is not a claim of
NPC navigation, accessibility compliance, collisions, animation or native
frame rate. J1 alone selects locations, physically tests the threshold,
camera, LOD transitions, doors and interior use, and integrates them without
making new households from this palette. The current world is untouched.

## Replay

From a clean scratch folder use Python 3.12, NumPy 2.3.5, Pillow 13.0.0
and locally installed DejaVu Sans. No network, workflow, build or APK.

    python3 -IB build.py .
    python3 -B validate.py . --render > checks.json

Seven generated files replay byte-for-byte. Positive checks include all six
GLB byte digests, format, primitive and triangle limits, identical near/far
bounds, and static clearances. Two negative controls detect a blocked
corridor and the wrong tier. The image is an offline CPU raster of the
same geometry, not Godot footage. No APK is authorized (LR‑085).
