# Upper watershed: a connected new route within the existing world

LR-009, LR-010, LR-031 and LR-034/038. Exact baseline `d5629e836913caed12db935b06205746406b8134`. This is a staged playable expansion, not a larger world rectangle, new city, AAA claim, signed APK or full release.

## What is playable

From **Чашмаи Сафо**, follow the original spring approach into **Роҳи пуштаи боло**: 774.759 m of newly authored mountain lane reaching the dry-stone **Гузаргоҳи боло** trailhead. A 43.924 m branch, **Пайроҳаи дидбонгоҳ**, reaches the low stone parapet and seating at **Дидбонгоҳи қаторкӯҳ**. **Айвони чашма** is a separate accessible roofed rest stop with two contextual seats. This is an open rest structure, not a house, irrigation simulation, shop or mission. The actual player's phone MapView uses these same roads and supports directions from Chashmasor to each stop.

The route uses original contour grading, retaining pads and existing cedar, stone and slate materials; no imported art, services or new assets. The first traversable spring-to-lane approach retains its previous ground (unchanged through z=1792 m), including the existing spring/stream bed. Dry cut-and-fill shoulders blend into the same terrain, and the branch and stops share its native streamed collision. The roughly 818.683 m surveyed route is separate from the 107.805 m physically walked below. All existing settlement definitions, IDs, original shore, bridge and stream data stay intact. The 1,536 × 2,048 m world envelope, stream grid and budgets, phone implementation, housing, wildlife and save/LAN schemas are untouched.

## Scoped native proof

Official Linux x86_64 Godot 4.6.3 (existing project pin; not 4.5.1) and normal prepared/imported assets. See the [layout](evidence/source17/upper-watershed-layout.json), [walk](evidence/source17/upper-watershed-walk.json), [regressions](evidence/source17/upper-watershed-regressions.json), [trials](evidence/source17/upper-watershed-trials.json) and [source hashes](evidence/source17/upper-watershed-sources.json).

- Layout 14/14. Exact old source comparison: 7,509 height, road, stream and water probes outside the intentional northern footprint, every original stream vertex/bottom, inland settlement definitions, and the original valley-to-spring phone route. New dry/gravel centreline 802/802 sampled points after the retained approach, maximum surveyed grade 14.51%; no discontinuous wall where the graded lane starts. All three destination pads and connected routes from Chashmasor validated.
- Shipped `main.tscn`, one initial pose at the eastern new lane. Actual W input and yaw walked **107.805 m** across three streamed cells to the shelter, with **197/197 native terrain contacts**, maximum ray gap **0.851 cm**, no unexpected wet state, maximum frame-to-frame motion **3.934 cm**. The real handset provider listed all three destinations. A real reachable/camera-selected seat offered and executed **Нишастан** and **Бархостан**. Native audio retired cleanly. Nine checks passed.
- Native traversal observed peak terrain **89 resident / 13 physics** and **23 active decor** cells (existing hard caps 384/240/96), **3,763,644 B** estimated streamed array bytes. This is one fixed-step headless leg, not a rendered frame-time, peak process RAM, thermal or A35 result.
- Preserved prior suite: layout 13/13; the independent exhaustive road/stream/water oracle now also covers the new separately indexed lane and footpath, with 12,249 exact probes on each of main and a concurrent worker; decoration 28/28 including the six exact original fingerprints and 96-slot stress; settlement bake 48 (unchanged authored settlement inputs).
- Retained an actual rejected 17.1%-grade attempt and corrected the surveyed elevations to meet the original chosen 15% ceiling. Two early walk harness failures also retained (typed dictionary and actual handset ownership path); neither counts as a gameplay pass.

## Reproduce and handoff

Prepare/import the project by its ordinary procedure; the QA copy from the exact base is local-only and is not shipped.

```sh
mkdir -p build
git show d5629e836913caed12db935b06205746406b8134:game/rural_layout.gd > build/upper-watershed-base.gd
godot --headless --path . --script res://qa/upper_watershed_layout_test.gd -- --base=res://build/upper-watershed-base.gd
godot --headless --path . --script res://tools/bake_settlements.gd
godot --headless --fixed-fps 60 --path . --script res://qa/upper_watershed_walk_test.gd
godot --headless --path . --script res://qa/rural_layout_test.gd
godot --headless --path . --script res://qa/rural_sampling_test.gd
godot --headless --path . --script res://qa/rural_decor_test.gd
python3 tools/rural_assets.py --check
```

Only `game/rural_layout.gd` and `game/rural_world.gd` change at runtime. Preserve independently authored house/fleet/fauna work; regenerate the rural manifest after combined inputs, and accept visual/readability, full connected foot/vehicle trips, meaningful services/NPCs, combined save/LAN, matched Android performance, memory and thermals separately. No full CI was duplicated on this helper draft (`[skip ci]`); that is not a passing release gate.
