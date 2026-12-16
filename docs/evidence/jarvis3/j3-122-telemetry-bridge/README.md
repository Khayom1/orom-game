# LR-122 · J3 per-tick pickup telemetry bridge

**Detached prototype.** This replaces a finish-position proxy **in this experiment only** with a bounded physics trace, not a stock-game hook. A scratch Godot project combines the original LR-119 pickup dynamics at `07144e70a89254677a387ec56243a34cfd677509` with a new observing subclass and a synthetic ground plane. Nothing is mounted into the game. The condition consumer is the unchanged Python model at `d1b37f195c881225d904aa9166df660dc6d450f8`. No world logic, persistent state, service transaction, network, artwork, APK, rendering, device test or actual vehicle data.

## What ran

- Official Linux x86-64 Godot **4.6.3.stable.official.7d41c59c4**, headless GodotPhysics3D, 60 physics ticks/s; two separate fresh processes **for each** of two cases. The two returns matched byte-for-byte, as did the two wall traces. Each project, cache and user directory is temporary. The runner verifies the engine and four upstream source hashes before use.
- In the clean case, after 150 warm-up callbacks a synthetic farm pickup accelerates, turns, receives soft and then hard brake input, reverses, then brakes again. The trace contains **481** boundary observations across **480** fixed steps (frames 152–632, 8 simulated seconds). A control run places a static wall across the path.
- `trace.json` and `wall.json` are original compact captures, including the final newline. `receipt.json` binds both SHA-256 digests, authored sources, pins, projected metrics, normalized condition input and before/after state hashes. Measurements below are rounded for readability, not extra precision claims.

| Flat-track measurement | Result |
| --- | ---: |
| Travel, sum of XZ center-of-mass segment lengths | 33.785 m |
| Net displacement, first to last XZ position | 15.654 m |
| Any service-brake input | 13.441 m |
| Hard service-brake input (at least 8000/10000) | 9.366 m |
| Nonzero throttle input, including reverse | 20.344 m |
| Negative throttle input only | 5.760 m |
| Modeled normal load, individual wheel range | 2081–5158 N |
| Actual tire load | **UNKNOWN** |

**Condition projection.** Integer segment lengths use floor to micrometres from mm-quantized positions, then floor to whole metres **once per window**. The synthetic one-window sample has ID 1, duration and assumed engine-on time 8 s, distance 33 m, throttle-distance proxy 20 m, hard-brake-input proxy 9 m. Throttle is not measured torque; brake input is not measured deceleration or a stopping distance. Engine-on is stipulated, not read from ignition. This fixture does not implement fractional carry between windows, cumulative saves or live sample sequencing. Input fields not observed here use the pinned model's defaults, including cargo load, road roughness, temperature and idle. Modeled wheel spring forces do **not** become cargo `load_bp`. Do not use these defaults as sensor readings.

Both `Sample.from_mapping` and `advance` ran against the pinned consumer, not a mock. A fresh fictional state advanced from 0 to 33 m and consumed 2 whole modeled mL plus a fractional fuel remainder. The short trip accrued fractional component wear, **no** crash damage. Repeating the same sample on the advanced state was rejected; replaying on the unmodified original reproduced the result.

**Negative control.** The wall generated 198 chassis-contact observations, frames 259–456. No condition sample was emitted. Contact counts are not an impulse, collision zone, severity or count of separate crashes. Any chassis hit anywhere, even on the last boundary, rejects the whole window. An independent authenticated impact source would be needed for damage.

## Trace contract and limits

Each row is `[physics_frame, elapsed_us, step_us, com_mm_xyz, velocity_mm_s_xyz, driver_bp, selected_gear, supported_wheels, chassis_contacts, modeled_normal_load_n]`. The driver vector is throttle, brake, steering in signed ten-thousandths (brake nonnegative). Model loads are the four actual **prototype outputs** in wheel order, not tire pressure or field telemetry. The subclass sets commands, invokes the unchanged parent force integration and reads its telemetry within the same callback. Row i's commands describe movement from i to i+1. The closing row has neutral input. Elapsed time is the rounded rational frame offset divided by 60, not an independently sampled clock; the separate step column comes from `state.step`. There is no wall-clock accumulation.

The adapter accepts one exact schema/profile, integral values only, at most 80,000 bytes and exactly 481 rows. It checks every pair, not just endpoints: contiguous frames, step and time alignment, 75 m/s speed and displacement caps, 3D position consistency with end-step velocity within 2 mm, and a 350 mm/s maximum velocity change per step. These are strict fixture gates, **not** universal road limits. All four wheels must be loaded for service projection; a malformed row, gap, jump-and-return, unknown field or collision rejects atomically. This does not authenticate a forged but physically plausible trace. Byte equality and source digests are reproducibility checks, not trust credentials. Fresh hashes are specific to this pinned binary and execution environment.

## Reproduce locally

Use Python 3.11+, Git and a local Git object directory that already contains both commits. No checkout, install or fetch is required. From the root containing these three directories:

```sh
P=prototypes/jarvis3/j3-122-telemetry-bridge
T=tests/jarvis3/j3-122-telemetry-bridge
G=/path/to/repo/.git
BIN=/path/to/Godot_v4.6.3-stable_linux.x86_64
python3 -B "$P/replay.py" --git-dir "$G"
python3 -B "$T/test_telemetry.py" --git-dir "$G"
python3 -BO "$T/test_telemetry.py" --git-dir "$G"
python3 -BO "$P/replay.py" --git-dir "$G" --godot "$BIN"
```

The first command validates **both stored traces** and recomputes the complete receipt, without invoking Godot. The final command recaptures both cases twice, checks byte identity and recomputes the receipt. Normal verification never overwrites evidence; the separate author-only `--emit` flag is only for an intentional fixture rebaseline. The 14 tests include an independent planar-distance calculation, threshold and time-boundary checks, duplicate prevention, masking wall contacts, mid-route jump-and-return on each axis, out-of-range or absent loads, altered producer bytes, and malformed JSON controls. The same tests run with and without Python optimization.
