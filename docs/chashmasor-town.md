# Chashmasor civic centre

This revision builds on the playable school, public police reception and rural hospital. It adds the market on the former vehicle alignment, two walk-in storefronts at the southern entrance, and two carriageways around the market instead of through it. The central spine and its crossings serve pedestrians. Existing homes, household IDs, school, hospital, reception and the live teahouse/workshop remain in place. The original regional earthworks stay authoritative; finished local roads and walkways follow the new design.

## Ground plan

All horizontal coordinates are metres in OROM's **X / Z** world plane. The building centre is distinct from the end of its public walking route. Definitions and paths are in `game/rural_layout.gd`; the on-screen phone map uses the same building and road data.

| Public destination | Building centre (X / Z) | Public approach (X / Z) |
| --- | ---: | ---: |
| Мактаб / school | 251.00 / 1530.00 | 257.05 / 1530.00 |
| Милитсия / police reception | 309.00 / 1530.00 | 301.08 / 1530.00 |
| Бозорча / bazaar | 280.00 / 1519.25 | 280.00 / 1527.75 |
| Беморхона / hospital | 255.00 / 1491.50 | 255.00 / 1483.70 |
| Дорухона / pharmacy | 269.75 / 1491.50 | 269.75 / 1487.80 |
| Мағоза / grocery | 295.00 / 1491.50 | 295.00 / 1487.80 |

The market has a public cross aisle and through aisle. Shopfront thresholds have independent collision for customer interiors. The additions supply the physical places, not new owners, prices, transactions, prescriptions or healthcare mechanics. No change to Android build or release configuration.

The plan drawing is available [here](chashmasor-plan/plan.svg); it is a game-data diagram, not a perspective render. Two surveyed bypasses join the established valley road, and the visitor parking lane connects to the meadow spur. The town now has a shelter with seats, a shaded pergola, a water garden, lamps and walkways beside active residential plots.

## Runtime verification

Use the pinned Godot 4.6.3 Mobile runtime and the ordinary project assets. The focused tests are `qa/bazaar_site_test.gd`, `qa/storefronts_test.gd`, `qa/town_map_test.gd` and `qa/chashmasor_street_test.gd`. Use native rendering for handset touch and an exact game replay (`qa/bazaar_game_proof.gd`); use an isolated Godot user-data directory to keep a player's existing saves untouched.

Asset generators are offline and separate from runtime: `tools/chashmasor_bazaar/`, `tools/chashmasor_storefronts/`, and `tools/bake_chashmasor_paving.py`. The near versions carry an atlas and detailed geometry; distant shells are separate and lightweight. Collision does not depend on the visual detail level.
