# LR-068 · Household calendar ↔ livestock plan bridge

**Proposal, not a scheduler or world integration.** Both planners are read-only dependencies. The adapter preserves existing roster/owner/caretaker/stable animal IDs; it does not put livestock in a home, assign a plot, claim welfare observations, edit navigation or touch save state. This repository branch intentionally does not copy the husbandry planner or inventory into the calendar branch.

## Dependencies and scope

- Calendar base: [#77 at `b8c485680021145271f8e07317c285067589b71b`](https://github.com/Khayom1/orom-game/commit/b8c485680021145271f8e07317c285067589b71b) with independently verified 36/36 on source commit `3b14ab5422435eb6b6acaccd78403b1812a12e55`; planner Git blob `2613855dfa755c7d47e4909d31c463710bd8e965` and roster blob `7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0` unchanged. Inventory Git blob `392302a76c852f7898ad32c9024c558e229bc2d2`.
- Tested/read-only husbandry source: [#75 at `afd63ca7b2c247c771fda5cedc1ae099cad111d5`](https://github.com/Khayom1/orom-game/commit/afd63ca7b2c247c771fda5cedc1ae099cad111d5); source Git blob `290c56a5569076d28f620f59191a06f716876b12`, identical to its independently tested code checkpoint `66e497f7656faf88825ab2439d7d4bd86d952ba6`.
- Inventory read-only evidence: [#61 `2618c9a357dc02066c126d130999efbb51bd38a7`](https://github.com/Khayom1/orom-game/commit/2618c9a357dc02066c126d130999efbb51bd38a7); authored identities and planned facilities do not confer access. The old p023 inventory row was explicitly unplaced; the adopted roster links it to `bog_infill_03`. The adapter uses that exact current home if and only if the caller resolves its matching site/location. It never adopts or changes a previously existing mismatched inventory home.

## Data flow

1. Supply one exact inventory owner row and current home-linked roster calendar request. Pass the actual calendar and husbandry planners as trusted callables. Require the same linked household/site/caretaker; a scheduled keeper must be an adult roster member. Do not pass a request that already has unrelated care promises. Supply per-group explicit simulated facility evidence, complete husbandry forecast, and named location mapping. A duplicate, absent, foreign or wrongly typed shelter/yard is not another property's fallback. This module does not certify the caller's facilities.
2. Produce a care-free calendar preview and use only that caretaker's contiguous `home_time` windows, excluding sleep, school escorts, assigned employment and other booked action time. The upstream husbandry call receives the exact day, seed, season, day light, explicit directional times/capabilities and previously confirmed simulation input if supplied; it remains responsible for feed/water/refuge and seasonal herd rules.
3. Validate the real appointment stream in full: exact caretakers/occupancy identities, case-specific action endpoints, timestamps, admitted path durations, daylight and safety, no overlap, group identity and receipt IDs. Translate each complete round trip into a shelter-anchored reservation plus true walking/escort/check itinerary. Every reservation for that day is submitted as **one atomic bundle**; if the calendar does not admit it identically, return no combined plan, no active offering and no receipts. No acceptance of partial turnout/without retrieval, no direct shortcut from home to yard.
4. For an admitted bundle, replace the caretaker's placeholder reservations in the returned calendar with the exact home↔shelter↔yard segments and verified work/escort phases. Non-care plans remain the actual calendar output, not rescheduled here. All endpoints are known caller IDs. No teleport, direct hidden minutes, fabricated observation or movement executor is used.
5. The caller may independently observe every required event of **that simulation**. `confirm_simulated_day` accepts only complete, unique, matched phase/ID/day/caretaker/location/time observations from the outstanding offer, then calls the actual husbandry confirmation and checks its state against that same proposal. At most one accepted simulation can be consumed per offer. Incomplete receipts may be retried; a new or rejected attempt clears stale state. The output is at most a simulation state candidate; this code neither writes a save nor certifies completed care in the real game. This is domain validation, not cryptographic attestation or login protection.

### Input shapes

- `stage_day(calendar_request, inventory_owner_row, environment, make_calendar, make_husbandry)`; `environment.facility_inputs` and `environment.forecast` use #75's capability schema. Optional `previous_simulation` is the already acknowledged prior simulation state, not ownership or production save data.
- `environment.facility_places[group_id]`: `{inventory_shelter_id,shelter_location,yard_location?}`. The inventory shelter ID must exactly match source. The resolved shelter must be an indoor, household-matching `kind:"care"` location in the calendar registry; optional yards must be separate outdoors places in that same verified scope. Habitual walking edges must be directional and timing must agree between planners including weather. The caller must not assert shelter presence or safe transit merely because this draft includes a design ID.
- `confirm_simulated_day(observed, acknowledge_upstream)` accepts explicit `kind:"observed_simulated_care", simulation_only:true`, plus `receipt, day, household_id, caretaker_id, group_id, phase, from, place, start, end`. The fixture supplies known simulated observations, distinct from issuing a plan; receipt strings alone are not observations. Returned `persisted:false`.

## Source contract checks and continuation

Read exact upstream appointment implementation and independently matched all 11 phase names. Cross-checked 12 inventory families, 16 unique group IDs and 48 unique animals against stable roster/caretaker IDs: 0 missing or underage keeper references, no source data rewritten. These are design rows, not 48 active livestock. The authored fixture uses both real planners and fabricated but explicit facilities, with correct directional 4/5-minute yard legs; no real shelter adopted.

For a future isolated run, stage only the adapter, its fixture, the exact calendar source, the exact #75 planner, exact #71 roster and exact #61 inventory in their original relative paths. Add a minimal project.godot with no imports/autoloads. With pinned Godot 4.6.3 stable run:

```sh
timeout 15s godot --headless --audio-driver Dummy --path . --fixed-fps 60 \
  -s qa/lr068_calendar_husbandry_bridge_test.gd
```

Require exit 0 and `LR068_CALENDAR_BRIDGE` JSON footer. The fixture covers real planner calls in a three-day snow→storm→clear sequence, three sheltered rounds and a paired turnout, exact caretaker travel, same-seed replay, timing refusal, unverified site or missing water, a child caretaker, no substituted inventory, incomplete/forged/duplicate observations, stale offers and a second cattle/companion household. Native bridge proof is pending; no Main, actual care/persistence, LAN, device or build claim.
