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

**View restriction:** this external harness sets **both** cameras to far240m,
near0.075m and FOV65, with third-person intent, yaw0 and pitch−0.18.
Tracked baseline far240m and source16 far640m are retained and their original
runtime values are recorded before the external override. This is a controlled
same-view coast supplement, **not source16's normal640m-view workload**.
The product camera files and original source16 CI profile remain unchanged.

Inspection disables persistence autosave, ambient soundscape and vehicle audio.
Both measurement processes explicitly select Vulkan, Dummy audio and1280×720.
There is no auditory assessment; original Android/audio evidence is separate.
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
  --vulkan-icd "$RUNNER_TEMP/toolchain/private-lvp.json" \
  --work "$RUNNER_TEMP/profile-projects" \
  --output "$RUNNER_TEMP/profile-result" \
  --passes ABBA --timeout 240 --import-timeout 300 \
  --recovery-run "$GITHUB_RUN_ID"
```

Success marker: `OROM_RECOVERY_PROFILE_OK`.
A refusal is exit2, with original logs and a failed partial receipt retained.
Existing work/output directories are rejected; they are never reused or rewritten.
Use new paths for any genuinely necessary follow-up.

The selected ICD JSON must resolve to a real driver library. If the installed
ICD uses a bare soname, the workflow creates a separate private ICD containing
the actually resolved absolute library path and retains the original ICD
provenance. The controller does not guess or silently fall back. Both are hashed
before and after; no silent Compatibility fallback is allowed. Match actual
adapter, resolution, quality, physics implementation, render scale and frame cap
across passes. Raw `DEFAULT` and `GodotPhysics3D` settings are accepted
only under the pinned engine when the sampled world and player expose the real
GodotPhysics direct-space/direct-body classes. A generic wrapper or Jolt class
does not satisfy that proof.

## What actually runs

Two clean project trees are exported from Git without links/submodules. No
tracked file is edited. Missing raw resources are restored only after bounded
ZIP preflight, hash, size, member inventory and CRC checks. Both projects use
each exact source's preparation pipeline: initial import, its own
`tools/configure_imports.py` when present, then reimport. Source16 additionally
runs its original `tools/bake_settlements.gd`, requires the actual
`OROM_SETTLEMENT_BAKE_OK 48` marker, and verifies all48 generated resources
against the generated manifest and its three generator hashes. No baseline
product code or old tracked art/licence/manifest is overwritten. Every tracked
Git blob is rechecked before and after each preparation stage; a mutation
aborts. Each stage retains its log, argv and elapsed wall time.

Every tracked source blob, raw asset and generated import setting is then
inventoried, including HDR, all48 current baked resources and their manifest.
Generated script UID sidecars are explicitly listed.
The project's binary `.godot` cache is fresh initially and may develop during
the same variant's passes; it is not presented as original or identical cache.

Default order is **A, B, B, A**, where A is baseline0.4 source and B is source16.
Each pass is a separate Godot process with separate userdata. A bounded AB-only
mode exists for an explicitly declared smaller run; its order remains in every
receipt. Each project is reused only for its own later pass, so warm-cache/order
effects remain visible in the individual results.

An external coast-only harness is derived from source16
`qa/profile_route.gd`. Its original eighteen-draw warmup is retained.
Immediately after that warmup, the external harness reads numeric camera
metadata outside the timed section. The actual timed section remains
byte-identical:

1. The same monotonic start and previous timestamp setup.
2. Sixty actual `frame_post_draw` intervals from the monotonic clock.
3. The same draw-call and primitive monitor reads and elapsed-time boundary.

Raw interval, draw-call and primitive arrays are copied **after** that elapsed
boundary. Only external output paths, the coast-only route, the declared common
camera override and read-only provenance are added. The original profiler and
product files remain untouched.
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
1280×720 and elapsed climate time0. After18 actual warmup draws and immediately
before the timed start, the harness stores camera origin, all three numeric
basis vectors, player feet, actual viewport, near/far/FOV, projection,
aspect policy, offsets, yaw/pitch and first-person intent. Every configuration
must match the declared common view; the actual original far plane must be240
for0.4 and640 for source16. Nonfinite, scaled or reflected bases are rejected.

Each pass is compared with the first pass: at most0.05m camera/feet translation
and0.5° per-axis orientation variation is permitted. These tight bounds allow
small support/smoothing variation of the same stationary authored camera rig
after the unchanged warmup; they do not assert pixel-identical images.
The full numeric transforms and every observed difference remain in
`view_comparison`. A materially different view is rejected. Climate advance,
renderer, adapter, backend, cap and readiness observations are also saved. Every pass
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
- `prepare-A-*` / `prepare-B-*` stage logs, with own-source import/configuration
  and the current48-mesh bake receipts;
- `1-baseline04`, `2-source16`, `3-source16`,
  `4-baseline04` report/log/original-coast-PNG/external-harness files;
- `summary.json`: per-pass actual numbers and explicitly limited scope;
- `source-proof.json`: new schema `orom-fresh-matched-coast-v1`,
  complete before/after input maps, original prepared artifact identity,
  controller/recovery-run identity and every listed output hash;
- `preview/PREVIEW_MANIFEST.json`: a maximum12MiB preview with original
  PNGs and JSON, all SHA-256-bound, `review_status: pending`.

Preview rows use `kind: profile_supplement`. The pipeline's `source_commit`
remains source16; each PNG separately names its actual
`rendered_source_commit`, so baseline images remain explicitly baseline0.4.
Rows carry original run and new recovery-run/controller provenance and explicitly say
**these new renders did not come from the original source16 workflow**. They
do not invent original-render artifact member IDs. No resizing or re-encoding
occurs. Full evidence remains in the separate recovery-profile artifact;
working product copies and import caches must not be uploaded.

A reviewer must actually open the final images before adding an attributed
visual receipt. No automated image approval, audio listening, Android result,
GalaxyA35 speed, thermal result, battery result, causal speedup or controlled
RAM saving follows from this comparison.

## Validation status at authoring

The executor was offline. Thirty-nine adversarial Python fixture methods were
authored for wrong origin/attempt/source, archive bounds/path/link collisions,
tracked-file preservation, changed Git blobs, unchanged timed operations,
raw statistics, effective backend/configuration, measured view mismatch,
source-native preparation/bake integrity, readiness and preview provenance.
They have **not yet been executed**, and no native profiling run has occurred.
The recovery workflow must run these tests before the first actual profile.
