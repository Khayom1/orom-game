# OROM LR-113-D / LR-122 · distant activity CPU, weather and cadence

**Offline source candidate only. Neither stock simulation nor near actors, weather, visuals, UI, routes or saves were changed.** No native timing, FPS, Galaxy A35 performance or actual fictional activity is claimed.

## One narrow reduction

The exact [public #90 distant logic](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/rural_life.gd) invokes `choose_activity` at the existing due time inside `_advance_far`. A decision can ask `service_status` twice when considering a bakery visit. It only needs Boolean `open`, but the full service function scans all 12 rural records and constructs staff IDs, hours, stock and reason fields even when closing hours or zero stock already makes a bakery visit unavailable.

The isolated helper does only the needed work:

- At the original shop decision points, only for the existing bakery type, require the same half-open opening hours and positive stock before looking for a current worker. Worker eligibility keeps the literal stock site/job, working activity, arrived flag, expected staff/assistant goal and record-to-anchor distance **strictly below 0.65 m**. It stops at the first eligible worker because only existence is needed.
- If the probe fails at the hunger branch, the same invocation need not repeat it at the later low-pantry branch. A true result still returns at the original decision point. No timer, persistent memo, actor/site batch snapshot, precomputed data or new worker list. The original service census, public response shape, phone and shop interactions stay untouched.
- All non-shop predicates and priority order remain. Literal night staggering, shelter boundaries (rain > .08, wind > .73, fog > .55) and work hours are the same. The far prefix still skips trip actors, updates needs, tests the same due time and preserves a retained route. The step is still 0.5 s with a four-step catch-up cap. The near path still calls the original chooser. There is no caller graft, locomotion, service action, staffing assignment, path, role or save change.

The source has twelve rural actors in Bogiston and Chashmasor, not the separate 159-person historical LR-117 roster. All fixture activities and staffing arrangements are inert. The separate earlier distant route-seed author packet remains sealed; no route geometry or algorithm from it was changed or duplicated.

## Counted portable work

The checker projects the exact stock and candidate GDScript branches, then counts lookup work while requiring equal outcomes. No precompute, position index or warm state is needed.

| Fixed decision fixture | Stock record visits | Proposed record visits | Stock → proposed records array copies |
|---|---:|---:|---:|
| Bakery closed, hungry, two potential inquiries | 24 | 0 | 2 → 0 |
| Bakery open, stock zero, two potential inquiries | 24 | 0 | 2 → 0 |
| Open and stocked, no eligible worker | 24 | 12 | 2 → 1 |
| Open and stocked, first and second workers eligible | 12 | 1 | 1 → 1 |
| Shelter preempts bakery | 0 | 0 | 0 → 0 |

In the first-eligible fixture one 12-reference array is still materialized; only one entry is visited. Full census callers still need the source function. Across 240,240 fixed combinations, record visits go 155,808 → 14,972 and array materializations 12,984 → 2,716, with identical outputs and identical calls to the shelter predicate. The combination mix is an adversarial grid, not a usage rate or actual CPU speed percentage.

Both modes reproduce all 62 named checks, the 240,240 decisions, 288 exact pre-route cadence-prefix cases and 11 same-timestamp readiness changes. Controls include exact and adjacent weather/hour and staff-distance thresholds, vertical distance, wrong anchor, arrival, changing stock, authority input freshness at the same time, trips, due times and retained routes. The stock post-choice route and movement are not part of the proposed helper. Standalone parsing checks syntax, not Godot typechecking.

## Replay

Use already staged immutable public #90 bare Git text objects, a standalone gdtoolkit/Lark directory and the prior frozen far-route package. The checker pins their bytes, reads no real assets or player state, and does not run the game.

~~~sh
set -o pipefail
python3 -IB qa/compare_far_activity.py \
  --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT" --prior-route "$FROZEN_ROUTE_SOURCE" \
  | cmp - source-replay.json
~~~

Repeat with `-IOB` for byte-identical evidence. Leave the original game active. Any graft requires independent review, separately authorized native typechecking and representative mobile profiling, and authorization for the exact stock change.
