# Суман / Suman • Rural health centre
**LR-087 • Original fictional village clinic, OROM J2.** This is one compact outpatient landmark, not a hospital, a map of a real institution, or a playable facility. Only the public waiting space is modeled. All dimensions and the fictional name are inventions. No people, personal data, logos, borrowed plans or real records are present.

![Open entrance: МАРКАЗИ САЛОМАТӢ](entry.jpg)

| Near | Distant |
| --- | --- |
| ![Standing seams, shutters and timber front](near.jpg) | ![Same view, simplified tier](far.jpg) |
| 5,880 triangles • 11,812 vertices • 369,108 B | 1,336 triangles • 2,676 vertices • 86,000 B |

![Public reception: ҚАБУЛ](reception.jpg)

## Integration handoff, not scene edits

- Both GLBs share the same ground origin beneath the centre of a 10.8 × 6.4 m shell. +Y up, +Z outward, 1 unit = 1 m. Bounds: X ±5.92, Y 0…4.925, Z −3.72…8.73 m. Reserve level ground for the **whole** ramp and an unobstructed approach beyond the toe. Do not centre on the asymmetric bounding box. Rotate the parent and proxy kit together about Y. Never resize one tier independently.
- Exterior identity: folded hipped roof and shade porch, painted doors parked open, a timber valance with inlaid diamonds, paired divided-light windows, pale rendered walls with a washable green base, pots and low rail. The windows are opaque painted impressions, not simulated glass. Inside are seats, a low counter, simplified public notices and manual Cyrillic lettering. Door leaves are a static open pose, not scripts or movable colliders.
- [clinic.json](clinic.json) provides separate walkable floor/porch boxes, ramp wedge (extrude the Z/Y cross-section across X ±1.08), 19 conservative solid AABBs and an entry profile. Keep one invariant proxy set, never swap nav/collision on a visual LOD change. Boxes simplify trim, planters, sides and roof, not roof access. Omit tiny contact details; use the .22 m floor plane rather than the 1 mm visual finish. This is an offline handoff; no game/import settings were changed.
- Approach from +Z down the centreline. Ramp has .22 m rise over 3.30 m (1:15), a flat porch and a 1.76 × 2.27 m doorway at Z 3.11. The model's 1.5 m wide × 2 m high straight clearance witness runs toward Z −.47. The script checks the open volume above the common .221 m threshold and verifies the separate ramp triangles; it does not test actual movement, wheelchair turning, handrail usability, or accessibility compliance.
- J1 must check level toe contact, slope and threshold tolerance, body/camera/NPC crossing, desk-side clearance, navmesh, lighting and tier transitions in a real scene before placement. No 40-household, map, NPC, runtime, CI, APK, signing or release changes. **Hold** if occupied, navigating, or viewing the lobby through the doorway: retain the near tier. For a trial only, switch to far below a projected 120 px shell width, return above 150 px; profile first. Far removes interior furnishings, plants and secondary trim; do not combine both. Rollback is omitting this optional isolated kit.
- Two opaque primitives per mesh: linear RGBA vertex paint on rough surfaces + hand-painted sign enamel. Both contain the same original embedded 512 × 128 RGB PNG glyph atlas; pool the material and texture if supported. RGBA8 full mip estimate: 349,532 B per unique upload, not device usage. No external URI or font. Local budget: near ≤8,000 triangles and ≤400,000 B; far ≤1,800 and ≤96,000 B, and ≤25% of near triangles. The counts are geometry, not FPS, actual draw calls or handset acceptance.

## Reproduce offline

From this directory with Python 3.12, assertions enabled:

```sh
python3 -I -B check.py .
python3 -I -B build.py fresh
python3 -I -B check.py fresh
cmp fresh/suman_near.glb suman_near.glb
cmp fresh/suman_far.glb suman_far.glb
cmp fresh/clinic.json clinic.json
blender -b --factory-startup -t 4 --python-exit-code 2 -P render.py -- fresh fresh-views
```

Use fresh output folders. The first three files replayed byte-for-byte locally; cross-platform math/compression may vary. The package-specific checker reads GLB headers, geometry/accessors, indices, normals and winding, bounds, clearance, manifest hashes, ramp/door geometry, atlas dimensions and budgets. It is not a Khronos conformance validator. Blender 4.3.2 Cycles imported both GLBs directly for the images above. Ground, daylight and a lobby fill light belong only to the QA render. Preview pixels may vary by machine.

## Context and rights

- The Tajik Ministry of Health [uses the rural health-centre category](https://moh.tj/kor-oi-tamiru-sohtmon-dar-doirai-loi-ai-millati-solimi-to-ikiston-bo-vusat-idoma-dorand/). The World Bank [describes rural centres as part of Tajik primary care](https://www.worldbank.org/en/results/2024/04/05/building-resilience-across-tajikistan-for-a-more-inclusive-economy). These support the institution type and Tajik title, not specific design details.
- UNESCO's [Silk Roads overview for Tajikistan](https://whc.unesco.org/en/tentativelists/5790/) describes a heritage of geometric decorative woodwork. The small porch motif is an original contemporary interpretation, not a copy or a claim that contemporary clinics all use it. The colour and massing, floor dimensions, interior and surrounding access are artistic choices.
- Geometry, scripts, bitmap glyphs, colours, manifest and rendered evidence were authored for OROM. The links above supplied context only; no third-party media or fonts are embedded. Project-owner use; this package does not grant a separate public licence or change repository terms.
