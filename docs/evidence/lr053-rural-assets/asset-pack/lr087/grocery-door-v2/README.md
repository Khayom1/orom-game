# LR-092 · ХӮРОКВОРӢ · grocery entrance v2

Asset-only successor to the grocery in
[`284c82d`](https://github.com/Khayom1/orom-game/commit/284c82db8791059681ddfcd6a5e246d19b034108).
The two stock shops, the corrected general shop, and the existing world are
unchanged. [Same-scale plan](grocery-swing.svg) compares decoded leaf cuboids
at 0°, 88° and 90° with the centered route strip.

## One matched package

Use [near](grocery-near-v2.glb) **or** [far](grocery-far-v2.glb), plus the
[independent leaf](grocery-door-leaf-v2.glb) and
[one grocery-specific contract](grocery-proxies-v2.json). It is a direct
record, not a map keyed by shop. It lists both shell hashes, the leaf hash,
19 fixed collision boxes and six convex moving leaf boxes. Keep the six
leaf boxes separate; a full-depth box near the axis would defeat the recess.
Do not mix a stock shell, stock leaf, or stock axis into this package.

Use shell-local metres, +Y up and +Z frontage. The origin is still centered
on the footprint at grade. Set the leaf origin to **(−2.029, 0.120, 2.220)**.
Start at Y yaw 0°, turn outward to −90° only, and do not overshoot.
`dynamic_door: false` is retained from stock: this source package does not
implement or enable native motion. JARVIS 1 owns the implementation and
verification of motion, appropriate physics margins, handling an obstruction,
and enabling passage only when fully open and clear.

## What changed

The stock panel overlaps the jamb by **3 mm** at full opening. In both decoded
stock LODs, shell point `(−1.990, 1.350, 2.235)` is on an actual jamb triangle
and strictly inside the stock leaf panel. The old centered 0.90 m route has
only **9 mm** additional space at the stop.

Widen the centered wall and trim opening from **1.08 to 1.20 m**, keeping the
2.16 m height, existing 6.40 × 4.60 m footprint, exterior bounds, existing
window, facade, threshold, furniture, canopy, ramp, and path anchors. Shift
the pin 15 mm forward in Z and offset the mesh back so its closed main panel
retains the same depth. The inner pull is 15 mm shallower and three raised wood
or glass inserts start 78 mm farther from the hinge edge to clear the architrave.
Only the two jamb-bearing walls and doorway header change among fixed proxies.

| Acceptance witness, both LODs | Stock | Corrected |
|---|---:|---:|
| Main panel to structural left jamb at 90° | −3 mm | +12 mm |
| Continuous conservative mesh and proxy separation, 0–90°, including floor | refused | ≥8 mm rounded |
| Centered 0.90 m obstacle-strip extra at 90° | 9 mm | 69 mm |
| Extra over 88–90° witness | below acceptance | 30.822 mm |
| Shell near / far and moving leaf triangles | 1,476 / 720 / 72 | unchanged |

Each GLB still uses one opaque primitive and no textures or external
resources. Binary size grew by 60 B near, 64 B far and 8 B for the leaf.
No original generator, actors, protected branch, workflow, or release changed.

## Rebuild and proof

From this folder under `lr087`, with Python 3.10+ and stdlib:

```sh
python3 -B verify_grocery.py
# Optional fresh folder for generated GLBs, contract and plan:
python3 -I -B build_grocery.py --output-dir /tmp/orom-grocery-door-v2-replay
```

The builder validates exact SHA-256 input files and reproduces the three stock
GLBs before changing authoring parameters in memory. The verifier replays all
five outputs byte for byte, decodes shell and leaf triangles, checks normals and
anchors, compares exterior bounds, and ties the moving proxies to the six
decoded solids. For each of three adjacent angle intervals it computes extrema
of every rotated cuboid corner and requires separation from the bounds of all
shell triangles and fixed boxes. The minimum proof guard is **5 mm plus 2 μm**
against numeric rounding. This is a conservative sufficient test, not an
engine collision margin, and it refuses any uncertain separation. Nine negative
controls per LOD reject stock geometry, inadequate stock route reserve, mismatched
shell or leaf, unrecessed trim, merged moving proxy, closed and premature
passage, and an artificially raised threshold.

The strip and interior turn witnesses are source-space obstacles at nominal
floor height, not player movement, ramp support or accessibility certification.
JARVIS 1 still needs a validated site, floor/landing fit, exact native pivots
and swept obstruction handling, player/NPC/camera passage in both directions,
LOD change with a live door and performance acceptance. No APK required here.
