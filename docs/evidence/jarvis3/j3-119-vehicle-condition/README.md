# LR-119 · Vehicle condition, wear and recovery prototype

This is one detached source lane. It adds no adapter, model, field or asset
to the stock runtime, JARVIS 2 files, `WorldSave`, mechanic placement or player
data. All test IDs, profiles and workshop handoff fixtures are fictional.

## Run from the separate branch root

Python 3.10+ standard library. No services, packages or live project required.

```sh
slug=j3-119-vehicle-condition
export PYTHONDONTWRITEBYTECODE=1
python "tests/jarvis3/$slug/test_vehicle_condition.py"
python -O "tests/jarvis3/$slug/test_vehicle_condition.py"
python "docs/evidence/jarvis3/$slug/replay.py"
python -O "docs/evidence/jarvis3/$slug/replay.py" | cmp "docs/evidence/jarvis3/$slug/receipt.json" -
```

CLI works on synthetic files/stdin only and writes its result to stdout.
It never searches for a game save, creates any file or updates an input file.
For an example isolated call:

```sh
module="prototypes/jarvis3/$slug/vehicle_condition.py"
box=$(mktemp -d)
python "$module" new "example:pickup" --profile farm_pickup > "$box/initial.json"
printf '%s\n' '{"sample_id":1,"duration_s":180,"distance_m":2000,"powered_distance_m":1800,"engine_on_s":170,"idle_s":10,"load_bp":3500,"roughness_bp":1100}' > "$box/sample.json"
python "$module" step "$box/initial.json" "$box/sample.json"
python "$module" inspect "$box/initial.json"
python "$module" factors "$box/initial.json"
```

## Portable state contract

Minimum input: `schema_version: 1`, a stable case-sensitive ASCII
`vehicle_id` (1–64 characters, letters/digits plus `._:-`, first character
alphanumeric), and **exactly** nine integer `components` from 0 to 10,000
inclusive. `10000` denotes unworn; `0` denotes exhausted or destroyed.

```json
{"schema_version":1,"vehicle_id":"example:pickup","components":{"tires":10000,"brakes":10000,"suspension":10000,"steering":10000,"engine":10000,"cooling":10000,"transmission":10000,"battery":10000,"body":10000}}
```

The normalized result adds `profile`, `odometer_m`, `fuel_ml`, `tank_ml`,
`last_sample_id`, `wear_remainder` (nine integer fractional carry values)
and `fuel_remainder` (integer). The neutral minimal fixture defaults to
the hatch profile, zero odometer and last ID, full tank and zero carry.
**This does not migrate old game saves** or infer a real vehicle's health.
Portable additive top-level metadata is preserved; supported JSON leaves
are strings, interoperable-range integers, booleans and null. Floats,
duplicate keys, deeply nested/oversized data, unstable identifiers and
invalid known fields are rejected. The handoff is canonical round-trip
JSON (UTF-8; binary64-safe integer domain; sorted keys). One record is at
most 32,768 bytes. Workshop may improve selected component health while
preserving the entire remaining record, including tiny accrued fractions
(less than one health point per component). Repair, parts, staffing,
authorization and costs are strictly outside this module. Refueling needs
an explicit valid `refuel(record, added_ml)` decision at the boundary;
it never resets condition or odometer.

## Telemetry and effects

| Input | Meaning |
|---|---|
| `sample_id`, `duration_s` | Contiguous ID for this stable vehicle; elapsed measured 1–3,600 s, not a wall-clock decay. |
| `distance_m`, `powered_distance_m` | Measured absolute rolling distance and subset using propulsion; never infer distance from elapsed time or supplied speed. Max 50 km per sample and plausibility cap 75 m/s. Short rolling/idle portions can coexist. |
| `engine_on_s`, `idle_s`, `starts` | Measured engine running/idle subsets and actual starts. Off and parked costs nothing. Idling consumes fuel; no passive timer destroys parts. |
| `load_bp` | Normalized measured stress/payload relative to profile. 0 = empty, 10,000 = reference, 20,000 bound for misuse fixtures. It is not kilograms. |
| `roughness_bp` | Measured normalized contact roughness (0 smooth; 10,000 lab extreme). It is not tire slip or a named material. The caller owns derivation. |
| `coolant_deci_c`, `overrev_s` | Measured coolant temperature in tenths of °C and seconds above declared adapter redline. The lab models heat above 108.0 °C only while running; over-rev driven by measured exposure. Neither is a real vehicle diagnostic threshold. |
| `hard_brake_m` | Measured distance subset under high measured braking load, not elapsed brake input; bounds repeated events. |
| `impact_delta_v_mm_s`, `impact_zone` | At most one isolated **delta-v** event per sample (impact speed is not the same), front/side/rear/underbody. 12,000 mm/s is this prototype's severe threshold, not an injury or real-world guarantee. Separate multiple impacts into sequential samples. |
| `towed` | Pure telemetry flag for an already-authorized recovery move from a future adapter. It permits rolling wear and odometer increments without fuel/drive hours or self-braking, and never relocates, repairs, charges or schedules anything. |

Use `advance(record, sample)` and commit the returned record exactly once by
the future owning authority. Reapplying an ID to the latest record is blocked,
but this pure model provides no external storage transaction, cryptographic
authority or ownership. Equally partitioned constant telemetry has identical
wear and fuel down to carried integer remainders. For varying conditions,
capture distinct intervals instead of averaging peak thermal/impact events.
Ground/structural condition, local impact effects and the driving decision
are separate outputs. A severe incident can require recovery; selected repairs
may then restore simulated availability. Weak batteries inhibit starts, not
already-running vehicle motion. A low fuel warning is distinct from a dry tank,
with an explicit refuel path. No artificial freeze, teleport, scripted slip,
random instant failure or timed penalty is implemented here.

`inspect_state` projects logical drive/limp/stationary/tow-only decisions,
visible-damage tier, noise increment, bounded handling/reliability and recovery
hints. The physics boundary is a separate `physics_factors` function with
exactly six raw [0,1] strength factors (tires, brakes, suspension, steering,
engine, transmission). Effective engine factor is `min(engine, cooling)`;
other factors normalize raw components directly, so the physics prototype owns
its handling floors. The adapter must enforce availability at its authority boundary,
not pretend that low health requires a physics freeze. Nothing applies these
values to a stock vehicle by itself.

## Calibration and evidence

There is **1× measured distance / engine exposure**, not a time-compression
wear multiplier. On the neutral hatch sample, 1,000 km costs 160 tire and
95 brake points, so an ordinary few kilometers do not materially degrade either.
Stress modifiers multiply normal rates and add workload-specific wear; body is
not a routine consumable. Baseline rates and severe/body/local thresholds are
deliberate game tuning, not a vehicle service, safety or repair specification.

Nominal fictional budgets are 7.5, 11.5 and 12.8 L/100 km (hatch, pickup,
district minibus), before load/roughness and explicit idle. The [EPA compact
comparison](https://www.fueleconomy.gov/feg/noframes/48494.shtml) and [EPA pickup
range](https://www.fueleconomy.gov/feg/bymodel/2025_Toyota_Tacoma.shtml) ground
the broad ordering, not particular OROM models. The district vehicle is a
fictional heavier minibus, not a branded EPA minivan. [U.S. DOE efficient
driving research](https://afdc.energy.gov/conserve/driving-behavior) supports
load/behavior effects; [NHTSA TireWise](https://www.nhtsa.gov/vehicle-safety/tires)
illustrates why wear is a service concern, not a single universal life number.
These references are qualitative constraints, not borrowed curves. Idle
650–950 mL/h assumes modest loads in the scenarios; real values differ.

The receipt captures actual source results:

| Synthetic journey | Fuel consumed | Selected end result |
|---|---:|---|
| Pickup, 25 km neutral | 3,116 mL | Tires 9,996; brakes 9,998; cooling 10,000 |
| Same 25 km, overload/rough/heat/over-rev/hard braking | 4,479 mL | Tires 9,989; brakes 9,981; cooling 9,164 |
| Front impact, 12 m/s delta-v | 0 mL | Body 2,000; cooling 2,600; tow only |
| Recovery tow, 900 m | 0 mL | Odometer 25,900 m, no autonomous repair, tow only |
| Targeted compatible repair fixture | No fuel change | Body and cooling only improve; drive event available |
| Hatch, 1,000 km neutral | Recorded refill fixture; no timed wear | Tires 9,840; brakes 9,905; body 10,000 |

Public CLI and 18 tests exercised normal/optimized Python, deterministic
save/reload and subdivided samples, 120 seeded condition cases, all four
impact zones, abusive exposure, no-motion/no-wear, saturation, strict
schema/duplicate/replay rejection, and recovery/targeted repair handoff.
`receipt.json` is byte-identical across Python modes and hashes its exact
implementation and unit test files. The targeted repair row validates the v1
condition record boundary; the separate workshop lane runs its own actual
service workflow replay. Native Godot condition mounting, real steering
cycles/surface calibration, scene collision/tow interactions, player saves,
device performance, APK and release are **not** verified by this lane.
