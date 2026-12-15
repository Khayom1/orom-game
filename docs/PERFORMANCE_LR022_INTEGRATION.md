# LR022: source16 / integrated1a4f quality-cost comparison

This is a new, narrowly pinned controller. It does not alter the original71914
capsule comparator,6fa9 native observer, prior failure receipts, or their limits.
It measures the cost of the **whole integrated quality candidate**, including
its changed assets and materials. It cannot attribute a difference to TerrainC4,
capsules, fauna, or another individual component without a separate experiment.

## Exact identities and input contract

| Input | Pinned identity |
|---|---|
| Accepted source16 | `1cefb799ad4b6519b02ead0aded31d546c5cdf31`, tree `f8faa0893de3858cf0817f9612856d8917aff082` |
| Integrated candidate | `1a4f06f39e851dfb640b876a29a2769231714b5b`, tree `1f5440ddfa7d008c58c8fed3cfbd0281b85d10ef` |
| Native observer/validator | `6fa9d81104d49b51a40d0ff0fb73b8f3399a9980`, six exact original files |
| Cache/condition library | `71914eb33c89b3ce159691b6c66957f132bda784`; original file SHA `ff9ab2e9202ad06cd8c9dcc93f357d51048bbf5702db77ca058e8c1bef9a72ff` |
| Engine | Official Godot4.6.3 Linux, SHA `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3` |
| Approved manifest | `qa/fixtures/mobile_quality_integration_1a4f.json`, SHA `553163f7636144bd59e8875bc0fac5cb6f02aaa591df1298fa569027c7afcd19` |

The manifest records all49 changed paths in game/shaders/assets/export settings:
25 asset/license/provenance paths,17 game scripts,6 shaders/includes and one
export configuration. Every tracked byte and executable mode must match its
exact Git tree. An untracked runtime script is rejected. The source16/capsule
five-file exception is not widened or reused.

All13 changed native raw resources have explicit per-source bindings: both
vehicle models, the goat, the dial SVG, and nine WAVs. Each binding includes raw
SHA/size, exact `.import` remap and settings, source/destination MD5, imported
payload SHA/size, actual4.6 binary header, external resource table, and UID.
Baseline absence of new integrated resources is enforced. External dependencies
are currently empty and must remain so; there is no general dependency bypass.
Runtime direct-path loaders are bound to the corresponding exact Git scripts.
An absent global UID mapping is permitted only because these verified loaders
use `res://` paths. A conflicting mapping or unresolved runtime UID is rejected.

The common599 asset/sidecar and595 imported-cache entries must equal the
reviewed source16 digest and each other. They cannot both be changed to some
equally wrong cache. All changed-resource exceptions are exact paths from the
manifest. The global UID/class/extension context is also checked before and
after native execution. The controller never imports, exports, rewrites caches,
or repairs a measured source view.

The RSCC reader checks bounded Zstandard blocks with the platform's real
`libzstd`; no extra Python package is needed. Binary layout references are the
versioned Godot4.6.3 files recorded in the manifest:
[file_access_compressed.cpp](https://github.com/godotengine/godot/blob/4.6.3-stable/core/io/file_access_compressed.cpp),
[resource_format_binary.cpp](https://github.com/godotengine/godot/blob/4.6.3-stable/core/io/resource_format_binary.cpp),
and [resource_uid.cpp](https://github.com/godotengine/godot/blob/4.6.3-stable/core/io/resource_uid.cpp).

## Reproduction, after an exclusive engine grant

Prepare two exact source views, materialize only the six unchanged6fa9 observer
files, and use separately verified imports for each source. The same frozen
observed-warm seed is copied into two independent consumers: no shared writable
inodes, no saved gameplay/settings, no mutations of the original seed. Its
origin remains the explicitly refused earlier cold diagnostic; cache provenance
does not retrospectively accept that old performance receipt.

```sh
python3 tools/recovery_owned_display.py \
  --config-source BASELINE/tools/local_render.py \
  --output FRESH_DISPLAY --cwd CONTROLLER_PROJECT --timeout 660 -- \
  python3 tools/mobile_quality_integration_pair.py \
  --baseline BASELINE --candidate INTEGRATED \
  --godot OFFICIAL_GODOT_463 --controller-commit EXACT_CONTROLLER_COMMIT \
  --output FRESH_OUTPUT --cases walk-village --weather fog --wall-budget 600 \
  --cache-seed-root ORIGINAL_SEED --cache-seed-manifest SEED_MANIFEST \
  --cache-evidence-zip ORIGINAL_COLD_EVIDENCE_ZIP
```

Set the explicit verified `VK_ICD_FILENAMES` and required `LD_LIBRARY_PATH`.
The display wrapper needs its own fresh output/cache paths. No invocation has
been authorized by writing this example. `static-open`, `static-village`,
`walk-village`, and `drive-stream` retain their original native cases. Default
resolution is1280×720;2340×1080 is a separate explicit observed pixel-budget
experiment, never a conversion to a phone's FPS.

Limits remain90s readiness,24 actual warm draws, at least60 actual intervals,
20 wall seconds for motion,120s per sample,360s per native process and600s shared
native budget. The owned display's660s bound covers preflight/copy/final proof
overhead.600s alone does not bound all controller work. There is no fixed FPS or
time-scale change. Ordinary motion retains AI, soundscape, persistence,
streaming and configured60Hz physics. Observed callback throughput must still
be reported; configuration is not proof of60 callbacks per real second.

## Outputs and interpretation

Each case retains `raw.json`, `summary.json`, original PNGs, `engine.log`,
process RSS observations, `inputs-before.json`, `inputs-after.json`, cache input
proof and `proof.json`. The top proof binds both child proofs and matched
conditions. A late input/UID/engine/backend failure revokes a native PASS.
The first failure stops the pair; no synthetic second result is substituted.

Static cases freeze ordinary callbacks after actual readiness and measure only
the rendering view. Motion cases use ordinary input and advancing authored
weather. The same initial weather is required, while actual weather/actor
trajectories are retained rather than falsely described as pixel-identical.
Performance monitors can lag up to1s. Report all intervals, including first-draw
stalls, raw per-pass geometry, memory, renderer timing availability and observer
overhead. llvmpipe GPU timestamps are software-renderer observations, not
hardware GPU or A35 measurements. No accepted native integration result exists
merely because the controller and its synthetic tests are published.

## Validation status

On2026-12-15 the49 new tests passed in0.901s (1.372s outer process), exit0.
They are explicitly synthetic resource/manifest/late-integrity fixtures plus
exact Git-object checks. They exercise missing/changed source inventory,
raw/import mismatch, dependency/UID errors, common-cache contamination and
late-failure revocation. Original log SHA:
`c26db145acdba130b63b7cff9cf159800cf45eb51ed998261e2e0603cee9b425`.
The test module SHA is
`78cd0361f02d24c8ffe39e2b01047c3366b2ea2ac73112b8e10cee979aec6a90`;
tested controller SHA is
`c93201f7a102844146a19792fc0dcc0e0aa8ef8df8715f028237cc3c4d51503f`.

A separate **read-only input preflight** completed at16:57:57UTC in2.007s,
without engine/import/export. It verified543 source16 and653 integrated tracked
blobs/modes, the3 baseline and13 integrated native resource bundles, and exact
common599 asset/sidecar plus595 imported entries. The candidate consumer uses
1,040 verified read-only links out of1,260 checked input files; the six observer
files are independent exact6fa9 copies. No extra generated-cache bulk copy was
made. The local consumer is
`/home/agent/orom-lr022-integrated-1a4f-view`; its preparation receipt SHA is
`8e1e20dbcfac4d5b3803502919c87b46ebaace59f45daa953e033f8d71708065`.

Those are code/metadata checks, **not an integrated native performance PASS**.
Actual rendering remains queued for a separate explicit engine grant. Prior
source16/capsule static and walking receipts, including the slower aggregate
candidate walking result and first-interval stalls, remain unchanged.
