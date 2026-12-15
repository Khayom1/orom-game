# Барқароркунии муқоисаи соҳил — source16

Ин controller муқоисаи **нав** месозад. Он далели гумшудаи 0.4-ро аз хотира
барқарор намекунад ва APK-и нави дигар намесозад. Натиҷа танҳо пас аз иҷрои
воқеии муҳаррик ва гузаштани ҳамаи санҷишҳои манбаъ қабул мешавад.

## Identity and scope

- Exact baseline source: `200f89d7a3a46e84c674d93ce3d2e8aedd45a401`.
- Exact current source: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Original source16 run: `49544759209`, attempt1.
- Official Godot4.6.3 binary SHA-256:
  `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
- Controller: `tools/recovery_profile.py`; no product runtime changes.
- This is a separate supplement. Do **not** pass its directory to
  source16 assembler's historical `--baseline-dir` /
  `--local-profile-dir` options: those deliberately require a different,
  preserved historical receipt that is unavailable after executor loss.

The baseline retains every tracked Git blob, including old art, licences and
manifests. Only missing, untracked raw assets are supplied from the ORIGINAL
source16 prepared-assets archive. When that archive contains different bytes
at a tracked baseline path, the tracked original wins and both hashes are
recorded. Thus this is **0.4 source with contemporary generated resources and
fresh4.6.3 imports**, not the historical0.4 APK or its original import cache.

Inspection disables persistence autosave, ambient soundscape and vehicle audio.
The controller observes those switches and refuses unexpected active services.
It does not call this a complete normal-game CPU/audio benchmark. The owner
benchmark in source16 Settings covers ordinary gameplay separately.

## Supported recovery job

Run only after the original source16 workflow has completed successfully.
Use a standard public Linux GitHub-hosted runner, Python3.12, Pillow11.3.0,
Xvfb/xauth, Mesa Vulkan and the exact official engine. No paid API, GPU service,
signing key, second APK build or second1440-second soak is required.

The separate collector's `--prepared-only` mode supplies:

- `ci/orom-prepared-assets.zip`: unchanged provider ZIP;
- `ci/orom-prepared-assets-receipt.json`: original artifact identity,
  provider digest, downloaded hash/size, member count and CRC proof;
- `ci/provider-run-after.json`: untouched successful original API response.

The profile controller validates those bytes again. It does not interpret
prepared-only recovery as full delivery acceptance. Its source Git database
must contain both full commits; a shallow current-only checkout is insufficient.

Example, with separate existing controller/game checkouts and fresh output paths:

```bash
python -m unittest discover -s controller/tests -p test_recovery_profile.py
xvfb-run -a python controller/tools/recovery_profile.py \
  --repo game \
  --prepared-zip "$RUNNER_TEMP/prepared/ci/orom-prepared-assets.zip" \
  --prepared-receipt "$RUNNER_TEMP/prepared/ci/orom-prepared-assets-receipt.json" \
  --run-proof "$RUNNER_TEMP/prepared/ci/provider-run-after.json" \
  --godot "$RUNNER_TEMP/godot/godot" \
  --vulkan-icd /usr/share/vulkan/icd.d/lvp_icd.x86_64.json \
  --work "$RUNNER_TEMP/profile-projects" \
  --output "$RUNNER_TEMP/profile-result" \
  --passes ABBA --timeout 240 --import-timeout 300 \
  --recovery-run "$GITHUB_RUN_ID"
```

Success marker: `OROM_RECOVERY_PROFILE_OK`.
A refusal is exit2, with original logs and a failed partial receipt retained.
Existing work/output directories are rejected; they are never reused or rewritten.
Use new paths for any genuinely necessary follow-up.

The selected ICD JSON must resolve to a real driver library. Both are hashed
before and after; no silent Compatibility fallback is allowed. Match actual
adapter, resolution, quality, physics implementation, render scale and frame cap
across passes. Raw `DEFAULT` and `GodotPhysics3D` settings are accepted
only under the pinned engine when the sampled world and player expose the real
GodotPhysics direct-space/direct-body classes. A generic wrapper or Jolt class
does not satisfy that proof.

## What actually runs

Two clean project trees are exported from Git without links/submodules. No
tracked file is edited. Missing raw resources are restored only after bounded
ZIP preflight, hash, size, member inventory and CRC checks. Both projects receive
fresh imports. Every tracked source blob, raw asset and import setting is then
inventoried, including HDR. Generated script UID sidecars are explicitly listed.
The project's binary `.godot` cache is fresh initially and may develop during
the same variant's passes; it is not presented as original or identical cache.

Default order is **A, B, B, A**, where A is baseline0.4 source and B is source16.
Each pass is a separate Godot process with separate userdata. A bounded AB-only
mode exists for an explicitly declared smaller run; its order remains in every
receipt. Each project is reused only for its own later pass, so warm-cache/order
effects remain visible in the individual results.

An external coast-only harness is derived from source16
`qa/profile_route.gd`. Its original measured block remains byte-identical:

1. Eighteen actual render draws of warmup.
2. Sixty actual `frame_post_draw` intervals from the monotonic clock.
3. The same draw-call and primitive monitor reads and elapsed-time boundary.

Raw interval, draw-call and primitive arrays are copied **after** that elapsed
boundary. Only external output paths, the coast-only route and read-only
provenance are added. The original profiler and product files remain untouched.
The report retains the original sampler's sorted indices30/57 for its p50/p95
fields; these are validated against the full60 samples and are not described
as a1%low or p99 measurement.

Before the original warmup, each pass waits at most90 real seconds for actual
player floor support and the coast stream-area readiness contract, when present.
Scene-construction and readiness times are reported separately. This is not a
claim that every distant background job is quiescent. The inherited30FPS cap
remains active; no `--fixed-fps`, MovieMaker, synthetic timestamps or
headless renderer is allowed for measurement.

The camera begins at the same coast setup, Balanced quality, adaptive-off,
1280×720 and elapsed climate time0. Actual camera/player start, climate advance,
renderer, adapter, backend, cap and readiness observations are saved. Every pass
must produce a nonblank original1280×720 PNG and a clean native log. Source,
raw assets, controller, engine and driver hashes must remain unchanged.

The controller refuses mismatched settings, missing samples, nonfinite values,
statistics that do not match the raw arrays, unexplained elapsed-time excess,
wrong renderers, missing actual physics identity and changed source bytes.
A failed pass is retained; it is not replaced by old measurements or renamed
into a success receipt.

## Output and publication contract

The fresh output contains:

- `before.json`: preparation/input provenance;
- `import-A.log` / `import-B.log`;
- `1-baseline04`, `2-source16`, `3-source16`,
  `4-baseline04` report/log/original-coast-PNG/external-harness files;
- `summary.json`: per-pass actual numbers and explicitly limited scope;
- `source-proof.json`: new schema `orom-fresh-matched-coast-v1`,
  complete before/after input maps, original prepared artifact identity,
  controller/recovery-run identity and every listed output hash;
- `preview/PREVIEW_MANIFEST.json`: a maximum12MiB preview with original
  PNGs and JSON, all SHA-256-bound, `review_status: pending`.

Preview rows use `kind: profile_supplement`. They carry the current source,
original run and new recovery-run/controller provenance, and explicitly say
**these new renders did not come from the original source16 workflow**. They
do not invent original-render artifact member IDs. No resizing or re-encoding
occurs. Full evidence remains in the separate recovery-profile artifact;
working product copies and import caches must not be uploaded.

A reviewer must actually open the final images before adding an attributed
visual receipt. No automated image approval, audio listening, Android result,
GalaxyA35 speed, thermal result, battery result, causal speedup or controlled
RAM saving follows from this comparison.

## Validation status at authoring

The executor was offline. Thirty-two adversarial Python fixture methods were
authored for wrong origin/attempt/source, archive bounds/path/link collisions,
tracked-file preservation, changed Git blobs, unchanged timed operations,
raw statistics, effective backend/configuration, readiness and preview provenance.
They have **not yet been executed**, and no native profiling run has occurred.
The recovery workflow must run these tests before the first actual profile.
