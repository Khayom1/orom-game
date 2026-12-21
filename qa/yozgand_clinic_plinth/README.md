# Two street-facing clinic wall finishes · review candidate

This is the existing **Ёзғанд rural first-aid site**, not the Panj hospital. Compare against the pinned entrance at 562947b (doors, sign, ramp and waiting room unchanged) and see the [original/classic Android visual review](https://github.com/Khayom1/orom-game/blob/1724d792a435325159af639ffc870d0dfedd33b8/qa/civilian_visual_review/classic-mobile.md). No other game's assets or source were used.

**Why:** the accepted sign read in the stock game, but pale plaster ran unbroken into the ground. The two street-facing wall bays, respectively 12.32 m and 7.32 m long, now have a 24 cm mineral finish at their foot. It uses the **existing** neutral mortar and unaltered plaster at their correct relative scale. The foot of the finish is slightly muted where road splash collects; there is no sun direction baked into it or painted contact shadow. Structural piers and gates remain in their existing places. This is an original design choice for the game, not a claim about the real village clinic.

**First attempt rejected:** painting an unused part of the atlas was conspicuous in both street shots, but the grazing-angle indoor sill also changed (280 pixels by >4/255 in the 832×468 control frame). Sampling a whole atlas at coarse mips can affect areas with otherwise unrelated UVs. Rather than excuse this as insignificant or add an expensive new surface, this pass preserves **both original texture payloads byte-for-byte**. It splits the two original street faces at the finish joint instead. There are no overlapping faces, trim overlays, new material, light, filter, or shadow pass.

- 8 new vertex records; 4 more triangles in the existing single yard primitive. Asset total: **6,286 → 6,290 triangles**, still five surfaces. The combined area, winding, plane, outside edges and height of the two original rendered panels are unchanged.
- Source GLB **544,476 → 544,756 bytes (+280)**. The baseline before the sign repair was 547,608 bytes. Source size alone cannot predict phone FPS or memory use.
- Independent binary asset audit: `evidence/source.json`. Only two original front-facing pairs are split. The glass, accepted exterior signs, interior signs, foliage, other faces and all material definitions retain their data.
- Rendering and physics are different checks. Rendering is from an isolated native Godot fixture with matched daylight and two eye-height 59° cameras, not a retail-phone screenshot. Source scores for the whole game, handset FPS/temperature and commercial parity are not supported by this one asset.

## Reproduce

Retrieve the existing GLB at commit 562947b; the author rejects an unexpected input SHA. NumPy is sufficient for the author and source gate; Pillow is for optional QA image comparisons. The game ships neither the QA scripts nor a new image.

```sh
python tools/yozgand_clinic_plinth/author.py accepted-clinic.glb /tmp/plinth.glb
python qa/yozgand_clinic_plinth/source_gate.py accepted-clinic.glb /tmp/plinth.glb
godot --headless --path . --script qa/yozgand_clinic_plinth/structure.gd
```

**Matched evidence:** [two street distances](evidence/two-distances.webp) (isolated fixture); 25 visible draws in both exterior views before and after, 14 indoors. The untouched interior control is identical in all 389,376 RGB pixels. The same 76 authored shapes/10 anchors retain their exact transform hashes. Both normal-import texture payloads are also byte-identical; complete imported scene and two textures: 667,209 → 667,287 bytes. [Native results](evidence/native.json) · [original captured image hashes](evidence/captures.json).
