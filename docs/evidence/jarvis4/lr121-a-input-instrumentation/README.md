# LR-121 A · Native touch input instrumentation

Standalone instrumentation for the pinned LR-121 native touch lab. This is
not a second touch implementation and does not modify, integrate, or load the
stock game. It uses only a temporary byte-exact copy of the earlier fixture,
a local installed Godot executable, and Python's standard library. It does
not download engines, read real devices or saves, or use the network.

## Run

From a checkout containing this package, point at a trusted local copy of the
original touch lab. If both packages are present in the same checkout,
the fixture option can be omitted.

    TOOL=tools/jarvis4/lr121-a-input-instrumentation/instrument.py
    python3 "$TOOL" collect --fixture-dir /local/copy/of/lr121-a-native-touch > first.json
    python3 "$TOOL" collect --fixture-dir /local/copy/of/lr121-a-native-touch > second.json
    python3 "$TOOL" compare first.json second.json
    PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v -s tests/jarvis4/lr121-a-input-instrumentation
    sha256sum -c docs/evidence/jarvis4/lr121-a-input-instrumentation/SHA256SUMS

The five expected Godot input files are pinned by hash. A mismatch refuses
collection before execution. The collector records the installed executable
version and binary hash, fixture manifest digest, driver hash, declared
workload, and coarse host class, without host identity or machine paths. Both
raw timings and their recomputed summaries are retained.

## What the observation measures

An actual Godot SceneTree loads the earlier fixture. The driver constructs
synthetic InputEventScreenTouch and InputEventScreenDrag objects, dispatches
them through the native root Viewport and drains the router intent. It checks
distinct native/emulated ownership for the same numeric index, a duplicate
down and late up per round, analog walking/running, unscaled look input,
independent jump/context taps, and ignored unknown drags. A small integer LCG
chooses cancellation and context-gate scenarios; Python establishes the
expected control counts independently before accepting each receipt.

The default seed is 1214103. Three untimed warmup blocks precede twelve
measured blocks, each with 24 rounds. One timed block includes event
construction, native dispatch, intent drain, and control bookkeeping. It
excludes process startup, warmup and receipt serialization. Blocks use
monotonic elapsed microseconds; nearest-rank p50/p95 describe only those
twelve blocks. They are not FPS, input-to-display latency, process CPU time,
GPU time, power, thermal behavior or a real interaction trace.

## Comparability and evidence

Compare exits **0** for matching declared inputs, **1** for valid but
noncomparable inputs, and **2** for malformed, unsupported or invalid
receipts. Different engine versions or executable bytes, fixtures, drivers,
seeds or coarse host classes reject the comparison without timing deltas.
Counter mismatches, false summaries, duplicate keys and nonfinite or malformed
timings are refused. Matching labels cannot certify equivalent hardware,
load, process scheduling or clocks. There is **no performance pass/fail gate**;
the invocation timeout is only a bound on the tool.

The included observation used **Godot 4.8.stable.official.6b1d9928d** headless.
It dispatched **9,792** measured events in **288** rounds, with 1,008 role
claims, 139 jump taps, 144 context taps, and 2,304 look samples. Its p50/p95
were 3,035/3,965 microseconds per block. A second run with the same declared
inputs gave p50/p95 of 2,474/2,938 microseconds with the same control counts;
that variation is not a speedup claim. An actual alternate-seed receipt
returned NONCOMPARABLE. Ten offline receipt controls also cover engine,
fixture and seed refusals and malformed or fabricated evidence.

**Not measured:** exact Godot 4.6.3, physical A35 input, rendered frames,
device FPS or latency, integrated stock-game behavior, or live resource use.
No APK, CI, protected merge, release or paid resource use.
