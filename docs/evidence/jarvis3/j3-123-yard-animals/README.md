# LR-123 C6 · Horse & Chicken

New, original colored geometry with inspectable joint pivots, two LODs
and separate horse feed and chicken peck arcs. The horse has a dark mane,
tapered long face and split front/hind leg geometry. The lightly colored
hen has a comb, wattle, folded wing panels, individually lofted toes and
raised tail feathers. Neither is a renamed or rescaled earlier animal.

![CPU projection from exact Godot horse and chicken poses](poses.svg)

The horse is inspired by the local Lokai type. [FAO’s horse-breed reference](https://www.fao.org/4/ah759e/ah759e13.htm)
records 1.42–1.45 m average withers for the historical examples described;
the original mesh is about 1.437 m at the withers. A [World Bank livestock
report](https://documents1.worldbank.org/curated/en/497431468309245848/pdf/T76780TAN0REVI1470IDASecM2009104091.pdf#page=23)
documents Tajik village backyard poultry; the model's 0.435 m **dorsal body**
height is authored, not a published local breed measurement. No photographed
animal, real anatomical scan, texture, external asset or external rig is
included. Shapes, palette and movement are original OROM work.

| Visual | Local measured mesh height | LOD0 triangles | LOD1 triangles | Active surfaces |
|---|---:|---:|---:|---:|
| Horse | 1.43683 m withers | 1,396 | 614 | 16 |
| Chicken | 0.435 m dorsal body | 1,292 | 618 | 12 |

Every active component is one opaque vertex-colored surface. All share one
fixture material, zero textures, and disabled cast shadows. In a real crowd
these per-animal resources still need measured Android batching/hardware
cost evidence. Horse 16 surfaces and chicken 12 are **not** production
draw-call measurements or a mobile acceptance statement.

## Interface

Create a standalone instance of `yard_visual.gd` and call
`configure("horse")` or `configure("chicken")`. It uses **+Y up, −Z forward,
meters**, poses in place, and accepts `set_visual_lod(0 or 1)`,
`pose(clip, signed_time_us)` and `blend_pose(from, from_us, to, to_us, weight)`.
The clip names and stable attachment path are in
[contract.json](../../../../prototypes/jarvis3/j3-123-yard-animals/contract.json).
Both leg segments solve from hip to independently planted sole, and act in
local space only. The near-ground chicken peck uses two eased pulses; the
horse lowers its head to a feed/trough-height visual target. The marker
`Neck/Head/MuzzleOrBeak` is not collision, an event or game authority.

Ownership remains with J2 for later approved behavior, feed, placement,
root movement, collisions, terrain fitting, AI, navigation and actual
world/save integration. The existing sheep/bird original and playback
kits and the cattle/goat kit stay disjoint; no producer assets copied.
**Dog and cat are still queued, not delivered.**

## Native and projection evidence

From the branch root, with Python 3.11+ and the SHA-256-pinned official Godot
4.6.3 desktop binary in `$GODOT`:

```sh
s=j3-123-yard-animals
python -B "tests/jarvis3/$s/replay.py" --godot "$GODOT"
python -BO "tests/jarvis3/$s/replay.py" --godot "$GODOT"
python -B "tests/jarvis3/$s/test_receipt.py"
python -BO "tests/jarvis3/$s/test_receipt.py"
```

Two isolated imports, preview executions and probes produce identical
receipts and CPU plates. They measure 570 poses, 13,696 projected viewport
checks and foot support with bounded solved joins. Across sampled walks,
the horse keeps at least two feet supporting and the chicken at least one.
The startup/dynamic flat floor was checked against actual hoof/toe meshes
and action geometry. The first failing peck was corrected before acceptance:
the final measured beak-tip minimum is 0.01964 m, not a contact event.
The six-panel 2,555-facet diagram was also rasterized with local librsvg/Cairo
for visual inspection; the two rows intentionally use separately labeled
scales. This is a CPU geometry diagram, not GPU render, shadow or device
acceptance. No stock game, APK, phone, commercial integration or native
field behavior was run.

Seven deliberate mutations are independently executed: two active LODs,
frozen walk, pairwise-biped support failure, over-low peck, broken ankle
join, illicit root motion and camera crop. Normal and optimized Python
also replay eight archived evidence/contract tests.

The standalone preview on a graphical desktop uses Space to change clip
and L to switch LOD. No GUI or real input device was tested here.
