# LR‑070 · Attribute one ordinary first-cold minibus attachment

**Diagnostic only; no product mutation or optimization.** Exact stock
[fleet #38](https://github.com/Khayom1/orom-game/pull/38)
`f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`.
[Rejected #47](https://github.com/Khayom1/orom-game/pull/47),
[#51](https://github.com/Khayom1/orom-game/pull/51) and
[#73](https://github.com/Khayom1/orom-game/pull/73) stay separate; no new
prefab, descriptors, cache or startup preload is proposed. The checked-in
game files stay byte-for-byte stock.

The aligned #73 baseline had 114.696 ms first-process attachment versus
25–38 ms for later target bodies. With warmed sections, later bodies dropped
to 1–11 ms but first attach and whole-route/frame/RSS gates did not improve
reliably. That observation does not isolate loader or physics code, nor
does it qualify any new implementation.

## Probe and its limits

- `tools/lr070_first_minibus_profile.py` verifies all four exact stock
  source SHA-256s and refuses missing or modified pinned inputs. It emits exactly
  two passive source overlays and a hash manifest in a brand-new directory
  outside its input checkout. It executes no Godot, Git write or production
  source change. The overlay is for a disposable native project only.
- The ordinary Sarband minibus registry, approach trigger and save attach
  still run unchanged. A fixed dry observer vantage is inside the real
  target bay radius and outside every other bay radius. The fixture reports
  unexpected/early native attachments instead of creating fake vehicles,
  removing content, or changing the game loader.
- Phase marks cover local factory/resource cache flags and native wall time
  for Script load, construction/configure, add_child/_ready, checkpoint
  attach and final bookkeeping. Nested signals identify colliders, original
  art mesh generation, doors, lights/gauges, audio lookups/player nodes
  and shadow/controls. Metadata is purely diagnostic, local and transient.
  It is not connected to game saves or the review branch's shipping code.
- Compare a fresh exact stock run and a fresh scoped overlay at the same
  observer with `qa/lr070_first_minibus_profile_test.gd`. Positive
  `-- --expect-probe` verifies nested wall-time sum and exact same body;
  stock without flag refuses instrumentation metadata. Record entire
  process user/system CPU, RSS, wall time and faults externally when useful.
  Phase intervals are **wall time with scheduling included**: a resource
  lookup interval is not separate disk or GPU attribution. Keep both
  exact receipts, disclose any instrumentation overhead or unexpected
  cache hit, and make no change without a dominant reproduced bottleneck.

The public [Godot 4.6 ResourceLoader reference](https://docs.godotengine.org/en/4.6/classes/class_resourceloader.html)
documents `has_cached`, a snapshot not a guarantee of earlier work.
[Godot's profiler guide](https://docs.godotengine.org/en/4.6/tutorials/scripting/debug/the_profiler.html)
describes why render cadence, idle/script and physics timings are distinct.
No BeamNG internals, commercial geometry/sounds or engine modifications are
used. No hardware claims can be inferred from a headless probe.

## Current evidence

**Supporting Python tests 5/5**, exact four old source hashes matched.
A deliberate initial test harness path error was corrected before this receipt.
The accepted test set confirms only two generated overlay files, original
inputs unchanged, exact action counts still present, duplicate/missing-anchor
rejection, tampered-source rejection, and no writing inside the original tree
or to a symlink destination. The native one-body matched probe has **not run**.
No timings from this instrumentation, performance fix, playable release or
physical device proof are claimed.
