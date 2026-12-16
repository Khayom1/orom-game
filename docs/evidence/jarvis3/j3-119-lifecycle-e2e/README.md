# LR-119: measured collision to portable service

This independent branch joins three exact, published J3 producer commits. It
does not modify them or load stock OROM, native save/Continue, a mechanic NPC,
an APK or Galaxy A35.

| Input | Exact commit |
|---|---|
| Standalone Godot pickup dynamics | `07144e70a89254677a387ec56243a34cfd677509` |
| Portable vehicle condition | `d1b37f195c881225d904aa9166df660dc6d450f8` |
| Portable workshop | `f66511f0df7e6617e4b2ff59b06ca69c30667ddb` |

## Observation versus model

Two fresh, separate official Godot 4.6.3 Linux desktop headless processes
ran the unmodified pinned `collision` script at 60 Hz. Both measured
11.5005 m/s peak forward speed before the wall, 0.0009 m/s forward speed
at the late exit sample, 15.5843 m final longitudinal displacement,
330 total ticks and zero-based hit-loop index 154. The late sample is taken
**25 braking ticks after detecting contact**. Peak minus late exit, rounded
to **11,500 mm/s**, is used only as a slowdown proxy, not instantaneous
collision delta-v or a force estimate. Removing the exact 150 setup ticks
leaves 180 observed active ticks, or **3 seconds**. The 16 m sample rounds
the projected displacement, not an integrated odometer; powered distance
uses the same proxy and engine-on time uses the active window after the
script commands launch. Those are explicitly modeling choices. No RPM,
coolant temperature, brake-distance, starting battery load, fuel flow or
other telemetry is inferred. Front is the approach to the fixture wall.

Both portable replays report non-severe classification; the proxy's speed
is **not** increased to hit the 12,000 mm/s severe threshold. Both begin
with the same six normalized physics factors (all 1.0), matching the Godot
fixture. With pristine body condition, the portable collision result is
10,000 → 7,180 and `repair_body` is absent. A separate explicitly synthetic
pre-existing cosmetic condition of 7,500 feeds the same measured-motion
row. Body does not affect the six fixture physics factors; after the same
2,820-point modeled body loss the ordinary workshop diagnosis offers body
repair at 4,680. That case is serialized and loaded in memory, quotes a
panel kit and one fastener, waits its modeled 125 game minutes and applies
8,500 body condition. Other condition, accumulated fractions, identity,
mileage and 36,999 mL of **modeled** fuel are unchanged by service. The same
order fails against live revised state. Changed driveline factors from the
collision are reported as condition projections only and are not reset by
body repair or re-measured in Godot. The inventory and times are fictional;
no economy is connected.

## Replay

Python 3.11+ (file digest API), Git and the SHA-256-pinned official
4.6.3 x86-64 binary are required for capture. Offline verification requires
only Python and the local Git repository containing the pinned commits and
objects. It checks source/receipt identity, exact discrete fields, finite
values and native tolerances, diagnostic gates and the deterministic lifecycle.
It cannot attest that a third party actually ran the fixture: use `run` for
a new capture.

From this branch root (set the two paths first):

```sh
s=j3-119-lifecycle-e2e
p=prototypes/jarvis3/$s/replay.py
e=docs/evidence/jarvis3/$s/receipt.json
export OROM_LR119_GIT_DIR=/path/to/local/repository/.git
godot=/path/to/Godot_v4.6.3-stable_linux.x86_64
python -B "$p" verify --git-dir "$OROM_LR119_GIT_DIR" --receipt "$e"
python -B "$p" run --git-dir "$OROM_LR119_GIT_DIR" --godot "$godot"
python -B "tests/jarvis3/$s/test_replay.py"
python -BO "tests/jarvis3/$s/test_replay.py"
```

The fresh run is bounded to the pinned fixture in temporary directories;
it checks both rows against the pinned standalone benchmark and requires
the same quantized sample. JSON output goes only to stdout; the stored
receipt has two independently observed raw rows. All 22 regressions passed
in each Python mode, including malformed, nonfinite, mixed fixture/vehicle,
mis-timed, stale inputs, false severity, disagreement, rejected binary and
receipt tampering. This is experimental cross-package evidence, not a
runtime bridge, save migration, native stock-game acceptance or device test.
