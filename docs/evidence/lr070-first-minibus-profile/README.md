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
or to a symlink destination. The native one-body matched probe completed as recorded below. No performance
fix, playable release or physical device proof is claimed.

## Exact matched native diagnostic

Official Godot **4.6.3.stable.7d41c59c4**, exact #38
`f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`, diagnostic source
`bc84cab7830e6232e80b06c08deb3093239adf9b`. Two independent private trees had the same cached
import inputs and identical fixture, verified against 21 listed hashes and
589 runtime file hashes. Prior stale terrain-bake outputs were excluded on
both. The instrumented tree alone received the two temporary overlays. Both
clean processes observed the same isolated Sarband vantage, sole real
`pool_sarband_02` minibus, parked-extra peak one, four original fleet slots
and 17 mapped bays.

| Actual first-attach wall stage | Instrumented run |
| --- | ---: |
| Uncached class Script load | 55.409 ms |
| Instance new | 1.328 ms |
| Ordinary configure | 0.062 ms |
| Native add-child/ready (includes authored geometry) | 33.987 ms |
| Checkpoint attach | 0.053 ms |
| Entry and post-ready finalize | 0.024 ms |
| Total measured attach | 90.863 ms |

Within native ready, original procedural mesh sections took **32.814 ms**,
audio lookup/player nodes **0.091 ms**, rigid-body/colliders **0.188 ms**,
doors/pivots **0.290 ms** and lights/gauges **0.479 ms**. Class Script was
absent in both the parking registry and the engine ResourceLoader cache at
the observation boundary. In this instrumented sample, Script load and
original mesh authoring together account for about **97%** of the attach
wall interval. Audio and checkpoint work did not dominate.

The uninstrumented stock attach was **76.871 ms** versus the probe's
90.863 ms, so do not quote the second result as a calibrated stock timing or
subtract that difference as proven probe overhead. The first process saw
4 major faults and 4,648 filesystem input blocks; the second saw 0 and 0:
likely different OS/cache conditions despite equal inputs/fresh profiles.
Actual process-level CPU/fault/RSS and raw nested stage receipts are in
[native-first-cold.json](native-first-cold.json). Measured phase intervals
are wall-time snapshots, not isolated I/O/CPU, render, FPS, or device
profiles. No optimization, proactive loading, menu stall, or release is
introduced by this diagnostic.
