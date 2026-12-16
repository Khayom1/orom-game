# LR-119: diagnostic and repair workshop prototype

The workshop is a standalone source model with a fictional fixture. It inspects
nine vehicle conditions, lists physically distinct repair and preventive options,
checks actual quantities in the supplied stock, and estimates game-time labor.
A repair can change only the named component(s), not replace or refill the vehicle.
The module does not open the game, deploy anything, or read or change real saves.

## Try it

Run from this branch root with Python 3.10 or later:

```sh
slug=j3-119-vehicle-workshop
p=prototypes/jarvis3/$slug
python -B "$p/workshop.py" diagnose < "$p/fictional_fixture.json"
python -B "$p/workshop.py" quote < "$p/fictional_fixture.json"
python -B "tests/jarvis3/$slug/test_workshop.py"
python -BO "tests/jarvis3/$slug/test_workshop.py"
```

The test suite sends a full `diagnose → quote → start → complete` sequence through
the CLI. The same operations are available in `workshop.py` as
`diagnose(vehicle, shop)`, `quote_service(vehicle, shop, service_ids, now)`,
`start_service(vehicle, shop, quote, now)` and
`complete_service(vehicle, shop, order, now)`. CLI writes one JSON object to
stdout upon success; any rejected request emits an error code and optional details
on stderr and exits 2, without a success payload. All times are integer simulation
minutes from the caller, not an operating-system timer.

## Contract

- **Vehicle input:** `schema_version: 1`, a case-preserving stable ASCII
  `vehicle_id` (including namespace `:`), and `components` containing tires,
  brakes, suspension, steering, engine, cooling, transmission, battery and body.
  Values are integers in 0..10,000. Metric values are illustrative game tuning:
  a condition flag requests inspection/recovery but neither teleports nor
  immobilizes an actual vehicle. Existing fields and unknown top-level JSON from
  the latest vehicle snapshot are copied through, including fuel, mileage, body
  condition when not selected, profile, sample IDs and both fractional accumulators.
- **Workshop input:** `schema_version: 1`, stable `workshop_id`, monotonic
  `revision`, `open`, `staffed`, optional `closure_reason`, and integer
  `stock` keyed by fictional SKU. Only the fixture or future authoritative J2
  service adapter supplies opening/staff availability. There is no mechanic AI,
  owner authorization, booking, queue, access check, scheduling, road placement
  or world integration here. Carry the actual J2 service gate rather than treating
  this fixture as a game-world source.
- **Read-only diagnosis:** shows condition bands and exact missing parts even
  when closed or unstaffed. **Quotes** explicitly select at most three distinct
  components, aggregate quantity, estimate labor, and expire to start after 15
  game minutes. `fee_minor_units: null` deliberately signals no connected
  economy: no wallet, currency, monetization or substitute fee.
- **Explicit start and completion:** accepting a quote yields a work order with
  a ready minute. There is no reservation; concurrent orders compete at atomic
  application. Completion requires the same identity, live condition, stock and
  revision, active operation gates and elapsed service time. Stock and selected
  condition are returned together in a fresh candidate state. A failed operation
  never partially spends parts, changes the vehicle or writes a file. One
  workshop revision is consumed on every successful candidate, even if no part
  is used. Reapplying a used order against live state fails.
- **Honest persistence boundary:** this pure function does not store its own
  clock, orders or ledger. A game host must trust only its own monotonic clock,
  authority, accepted order and latest snapshots; hashes are conflict markers,
  not authorization or signatures. The host must compare-and-swap both records
  atomically using current versions, preserve live opaque fields and update the
  shop revision on any authoritative change. Replaying an old snapshot in a pure
  test intentionally reproduces results. The prototype does not claim
  transactional storage, worker reservation, save compatibility beyond the
  declared portable JSON, network security or production concurrency.

## Acceptance evidence

The sample asks for brake replacement and an oil service. The quote uses two pad
sets, one brake-fluid unit and one oil unit over 84 game minutes. On completion,
brakes move from 2,400 to 9,400 and engine condition from 7,800 to 8,300. Other
components and the 28,703 mL of fuel are unchanged; stock and revision move once.
A severe engine fault is not eligible for a preventive oil-only service. All
repair targets are bounded below 10,000, including full part replacements, and
do not update unselected components.

31 tests passed under ordinary and optimized Python: real CLI replay and rejection,
timeouts/stock/staff gates, stale and tampered identities/condition/stock/tickets,
exact part debits, one-time live-state application, namespace preservation,
out-of-range and duplicate JSON controls, and deterministic portable round trip.
These are source/fixture tests, not a native Godot, Android, Galaxy A35,
physics-performance, live mechanic or game acceptance claim.
