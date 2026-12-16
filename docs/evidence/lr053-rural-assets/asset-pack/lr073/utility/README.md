# Along the water line · LR-073 utility props

Eight original forms in [16 static near/far GLBs](../../../../../../assets/rural/reference_pack_lr053/lr073/utility/inventory.json),
based on #64 at `bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c`.
The courtyard collection is a **separate** half of LR-073. Nothing here
changes a scene, interaction, farm simulation, import list or collider.

![Canal and garden props, matched near and far views](plate.png)

## Reference trail and placement

* **Canal turnout and standpipe.** The [World Bank project appraisal, paragraph 26](https://www.gafspfund.org/sites/default/files/inline-files/Tajikistan%20GAFSP%20PAD.pdf#page=36)
  describes irrigation gates, valves and hydrants in Tajikistan. The former
  spans a small ditch, flow parallel to Z; seat its sill below the bank.
  The latter is for a piped plot, with the outlet facing +X. Neither prop
  operates. They represent different water systems, not a matched pair.
* **Coil, watering can and garden rake.** [FAO's Khatlon account](https://www.fao.org/europe/news/detail/Drip-irrigation-boosts-water-efficiency-for-Tajik-farmers/en)
  describes irrigation lines and garden plots in Abdurahmoni Jomi,
  Vakhsh and Yovon. The green line rolls into one spiral; the hollow
  can has an arched carrying handle and a smaller tilting grip. Set
  both on flat ground. Lean the rake back against a solid support at
  negative Z rather than leave the ten teeth balancing it in a path.
* **Nursery flat and grading sieve.** FAO reports [school greenhouses in
  Vakhsh district](https://www.fao.org/europe/news/detail/FAO-opens-greenhouses-in-schools-in-Tajikistan/en).
  The flat has ten shoots at staggered heights and two unfilled planting
  positions; its far model drops the individual soil plugs. The wood
  hoop has a coarse open grid for grading, not a solid tray or a flour
  sifter. Place flat on benches, out of character paths.
* **Vine trellis.** A [Ghafurov District study](https://doi.org/10.3390/agronomy10060818)
  discusses grape training systems in Sughd. These original split-arm
  supports carry six strands parallel to X. Seat both posts on one grade.
  Keep the full frame off paths: none of the spans imply safe headroom.

These are contextual references, not evidence that any particular fitting,
dimensions or colors are used at a named location. No scans, external
meshes, textures or photographic material were copied. The new visual
art follows the [rural CC0 1.0 dedication](../../../../../../assets/rural/LICENSE.txt)
to the extent applicable. Code retains the repository code license.
[Source](make_utility.py) uses the pinned [LR-053 GLB writer](../../build.py),
which is why that writer appears in the generator metadata. The source
manifest here is local to this packet; the shared runtime manifest is untouched.

## Static budgets and validation

| Form | Near → far triangles | Near → far GLB bytes | Near extents X × Y × Z (m) | Min mask IoU |
|---|---:|---:|---|---:|
| Canal turnout | 596 → 132 | 30,392 → 8,808 | 1.294 × 1.105 × 0.543 | .974 |
| Standpipe | 1,272 → 304 | 41,652 → 12,204 | 0.459 × 0.813 × 0.354 | .959 |
| Coiled line | 1,696 → 436 | 44,200 → 11,864 | 0.624 × 0.060 × 0.592 | .883 |
| Watering can | 1,556 → 232 | 52,652 → 11,220 | 0.621 × 0.355 × 0.261 | .931 |
| Garden rake | 660 → 196 | 34,036 → 11,192 | 0.464 × 1.490 × 0.278 | .902 |
| Nursery flat | 1,468 → 276 | 51,544 → 21,564 | 0.494 × 0.163 × 0.370 | .961 |
| Vine trellis | 968 → 188 | 46,300 → 8,928 | 2.176 × 1.981 × 1.136 | .906 |
| Grading sieve | 1,528 → 360 | 51,916 → 22,304 | 0.554 × 0.110 × 0.564 | .929 |
| **One of each** | **9,744 → 2,124** | **352,692 → 108,084** | | **.883** |

Each GLB uses one opaque indexed surface, linear RGBA8 vertex colors,
zero textures and no UV dependency. The material matches the base pack;
draw calls are not automatically shared. Use one tier per placement at
unit scale, +Y up, Y=0 at contact. Proxy hints are null: these are visual
references, not collision solids. Check hose corner shapes, wire and
sieve aliasing and small leaf transitions under the intended camera
before selecting swap distances. GLB file sizes are not GPU byte counts.

From the repository root, with Python 3:

```sh
d=docs/evidence/lr053-rural-assets/asset-pack/lr073/utility
python3 -B "$d/verify_utility.py"
python3 -B "$d/verify_utility.py" --plate /tmp/orom-utility.png
```

The first command checks the byte-for-byte rebuild, identities, index
coverage, contact plane, closed edges, normals, signed volume, per-tier caps,
LOD extents, total GLB budget (512 KiB) and three malformed input controls.
All 16 files also passed Khronos glTF Validator 2.0.0-dev.3.10 with no
reported issues. The second command needs NumPy, Pillow and DejaVu fonts.
It checks silhouette overlap at six azimuths (30°, −38°, 78°, 0°, 143°,
202°) using the [software rasterizer](../../plate.py), one scale per pair,
and a minimum intersection-over-union of .84. This measures coverage,
not color accuracy or temporal stability.

[Shell checks](contact.py) run with `--plate`, or separately with
`--contacts` and NumPy. The first pass found **seven floating crowns**
in the far nursery. The revised far geometry has connected stems and
paired leaves; every one of the 359 geometric components across the 16
files now connects to its support in the intersection graph. The test
also rejects a deliberately lifted crown. Intersections are intentional
joins, not Boolean unions or proof of physical stability. No Godot,
handset, APK or live frame-rate claim is made.
