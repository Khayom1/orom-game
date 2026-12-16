# LR-068 | Weather-aware daily livestock planning

Additive game planning module on exact #61 `2618c9a357dc02066c126d130999efbb51bd38a7`.
The upstream roster/inventory identifies **12 design candidates**, not active
households. The planner writes no save, makes no world edits, spawns no
animals, and has no SceneTree dependency. Every decision carries
`simulation_only: true`. Supply/projector readiness and observable gameplay
are separate gates.

## Why these rules

- The [FAO Tajikistan livestock appraisal, p.55](https://www.fao.org/fileadmin/templates/tc/tce/pdf/Appendix_7_Tajikistan_Appraisal.pdf#page=55)
  describes seasonal movement of small-ruminant flocks, village winter
  pasture, and scarcity of winter feed. The game models local fenced yards
  near the house, not long-distance shepherding, and conservatively uses
  the shelter option in its winter calendar.
- The [WOAH dairy cattle welfare chapter](https://www.woah.org/fileadmin/Home/eng/Health_standards/tahc/current/en_chapitre_aw_dairy_cattle.htm)
  identifies appropriate feed, clean water, weather protection and the
  environmental/animal variables that affect heat stress. The game accepts
  a bounded forecast and a verified refuge/continuous-water capability,
  not a universal numerical temperature or a drinking ration.
- The [FAO small-scale poultry housing chapter](https://www.fao.org/4/Y5169E/y5169e05.htm)
  describes chickens' night shelter, clean drinking water, and age-specific
  feed access. [FAO family poultry production systems](https://www.fao.org/poultry-production-products/production/production-systems/en)
  distinguishes restricted outdoor ranges with shelter from fully confined
  housing. Chicken broods remain with their authored guardian; duck
  groups use their own shelter/feed/water contract, not a communal pen.
- No treatment, diet quantities, real-weather thresholds, husbandry
  prescriptions, prevalence claims, or biological growth model are
  implied. Timing, trip lengths, daily count of check rounds and all site
  capabilities are authored game inputs. Nothing limits animals to
  drinking during the checks. Dog/cat rows are companion refuge/feed
  routines, not ruminant pasture clients.

## Input contract

Call `HusbandryPlanner.plan_day(inventory_household, context, previous={})`
using one exact #61 row. Integers survive JSON serialization as integral
numbers; minutes are half-open `[start,end)` with day ending at 1440.
Context fields:

| Field | Expected input |
|---|---|
| `day`, `seed`, `season`, `dawn`, `dusk` | Calendar ordinal, stable fictional seed, season, useful daylight window |
| `caretaker_id`, `caretaker_windows` | Exact authored responsible adult; sorted nonoverlapping availability after other household duties |
| `weather` | Sorted contiguous segments for the entire day; `clear`, `light_rain`, `heavy_rain`, `snow`, `high_wind`, `heat`, `wet_ground`, `unknown` |
| `facilities[group_id]` | Exact group mapping with shelter access minutes, capacity, continuous safe water, dry/forecast-safe refuge, feed and verified age-separated feed for dependent groups |
| Optional outing capabilities | In-range fenced yard, independently verified route/refuge/water along yard and travel, separate dependent-area protection, explicit there/back minutes; adult-only light rain also needs verified footing |

Missing shelter/continuous water/necessary capacities, a malformed forecast,
bad guardian links, or unavailable person-time block the entire schedule
with no appointments or history. Invalid optional access, hazard tags or
insufficient time do not block a valid shelter schedule. Calves, kids,
lambs and chicks are scheduled with their same-group adult guardian,
never independently transported. Pen access and supply fields are
verification inputs, not inferred from the inventory's placeholder rows.

## Output

- Essential rounds allocated first: morning and evening feed/condition/
  supply check, plus midday shade/refuge/condition check for livestock and
  poultry. Distinct companion workload. Each person slot explicitly walks
  from home reference to shelter, does work, and walks back. No overlap
  with another action by the assigned caretaker. Availability outside the
  household input is for the broader calendar to enforce.
- A valid turnout reserves caretaker escort out, walk back, future walk to
  collect, escorted return, and actual additional walking for the midday
  check if away. At most one clearly bounded outing per group per day.
  A group begins and ends at shelter. Sheltering, travel and yard occupancy
  have continuous water assumptions verified in each active area.
  A forecast changing within a day can shorten the outing or shift it
  after unsuitable weather; unknown is never treated as clear.
- Schedule hash-derived offset uses day, home, group, phase and prior
  shelter streak. Stable IDs survive one-day replay without side effects.
  The previous state must be for the same exact household/seed and
  preceding day, with compatible group IDs and bounded streak counters.
  The planner emits `state_if_completed`; stage only on exact simulated
  required event receipts via `confirm_simulated_day`. A proposal is
  not an observation of care. There are no persistence or routing hooks.
  Nearby site capacity, concurrent households, real routes, role
  arbitration, live mid-day emergency replanning, shelter/weather
  clearance and save integration remain future runtime gates.

## Native unit proof

Run exact source pinned Godot 4.6.3 against a private detached snapshot
with an ignored build directory, only the committed inventory as data:

~~~sh
godot --headless --audio-driver Dummy --path "$PRIVATE_SNAPSHOT" \
  --script res://qa/livestock_husbandry_plan_test.gd
~~~

The fixture evaluates all 12 exact #61 rows using fabricated capability
and weather inputs, and checks capacity, trip timing, complete water
coverage, actor schedule exclusivity, shelter fallback and save-shaped
multi-day replay. Numerical counts are fixtures, not observations.
The first exact source checkpoint `42be4ce2baaed2020177f73bcd97f07c3b4d841b`
was rejected before any assertion: a fixture Boolean computed from JSON
fields needed an explicit GDScript type. The stopped run's log SHA-256 is
`843b6c8f702fa77376a29dcf195cca45ab605a91ee8090ddad343281e8c45417`.
The correction declares dynamic-sourced local booleans and a receipt string
explicitly; no schedule logic or conditions were weakened. Native replay pending. No playable households,
ownership, world motion, scenes, APK, LAN, or handset performance claimed.
