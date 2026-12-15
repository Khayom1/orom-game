# One isolated public-runner water verification

This verification branch is descended from the source-only water candidate
`98d8b14ebdfd5630449a2c7694403df04233e926`, then its exact one-record provenance
successor `74b46a96b18c8a04752fbf99ba648d23f6633cfe`, then the new-observer cap
correction `810c8fa6b2a9a72ad661558d4972119338e4c563`.
The source parent for this review is its clear-weather guard successor
`f812ade55037ab8a8ceb66327cff3b39b5a0e374`, tree
`fcec99dc122ed9b472a4650f8257b90257ca7210`. Its failed df5 native130/131
result and still-unverified GPU parity are recorded in `WATER_AIR_17.md`.

The observer-cap correction changes only the additional timing QA: shipping selector0
means30 FPS, so that explicitly uncapped shader experiment sets the real engine
cap to0 after applying settings and records/requires0 in all480 samples, every
block boundary and the final report. The original weather and Night observers
remain byte-identical. The original rural asset verifier now passes18 records;
there is no stale-provenance exception. Native/render acceptance is pending.

## Review and launch boundary

Review branch: `quality/orom-water-clear-guard-verification`.
Reserved run branch: `verification/orom-water-air-run`.
Workflow: `.github/workflows/water-air-verification.yml`.

Only a push to the reserved run branch matches the workflow. Publishing the
review branch does not launch it. Do not create or update the reserved ref
until the lead approves the reviewed commit. There is no PR, schedule,
repository-dispatch, main-branch edit or automatic source16 rerun.

A newly introduced `workflow_dispatch` workflow needs default-branch presence
for its initial dispatch. The explicit reserved push ref avoids modifying main:
[GitHub workflow event documentation](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_dispatch).

The job is admitted only for the actual public `Khayom1/orom-game` repository
and exact reserved ref. It uses standard `ubuntu-latest`, read-only repository
permission, a65-minute overall bound, and no self-hosted/larger/private runner,
paid service, deployment, APK export, signer or private API. Standard public
Actions runner execution is the intended zero-cost route. No workflow has been
launched by preparing these files.

## Exact inputs and original preparation

The checkout is the triggering full commit. The controller requires its parent
candidate tree and verifies that the only additions are seven support files:
the YAML, this document, the controller, its tests, the exact two-file original
raw-restoration helper/test pair and the previously reviewed
`recovery_owned_display.py` (SHA256
`cff1377990e80717194ad4f70e25be5b8f2ec735571a7abe1b88bcd0d8b81f13`).
Every tracked file's actual Git blob, mode and SHA256 must match the checkout.

Engine download is the same official4.6.3 Linux release used by Android CI. Its
official SHA512 list, archive SHA256 and executable SHA256 are checked. No
Android SDK or1.26GB export-template archive is downloaded. Original licensed
raw inputs are restored from one immutable successful source16 artifact with
all metadata, ZIP/member hashes and CRCs verified. No old import cache or asset
generator is executed. All original asset verifiers, including rural provenance,
still run against the current candidate and its exact restored raw inputs.

`build/.gdignore` is created before import. The normal first import, compression
settings, second import and deterministic48 settlement-mesh bake are retained.
Source16's raw evidence is not copied into this checkout or imported as art.

The actual system64-bit lavapipe ICD is selected unambiguously. If its library
path is relative, only that path is resolved in a copied ICD; the original JSON,
resolved JSON and actual implementation SHA256 are recorded. Mesa/package
versions are recorded rather than represented as the prior local backend.
Sources, prepared assets/imported files, engine and Vulkan implementation are
bound before and after every accepted stage and again at final admission.

### First public-runner setup failure and narrow dependency correction

The original48f run49616079703 completed with failure on2026-12-15 at18:33:59 UTC,
before any Godot acceptance observation. Its Ubuntu26.04.1 runner installed
Blender5.0.1. The glTF importer in `tools/optimize_rock.py` could not import NumPy:
the pinned pip package belonged to actions/setup-python3.12, while Blender used
its separate distro interpreter. The full original job log and failed artifact
16916306161 remain evidence, not a passed native run.

The successor explicitly installs `python3-numpy` with the distro Blender and
runs a bounded30-second background/factory-startup interpreter preflight before
asset preparation. `--python-exit-code 1` makes a Python failure fail the step;
the success marker is emitted only after importing NumPy and records the actual
Blender, Python, NumPy version and module path. The hosted Python pins, original
asset conversions/verifiers, all native/render observers, their bounds and
one-day artifact retention are unchanged. Synthetic tests execute that exact
preflight expression with a missing module and a successful explicit fixture;
they do not claim the corrected cloud environment has run.

### Second setup failure and exact raw-input recovery

The corrected eec6b213 run49617477562 ended at18:39:59 UTC with another setup
failure, also before any Godot observation. The actual NumPy preflight passed
(Blender5.0.1, Python3.14.4, distro NumPy2.3.5), and photographic rock preparation
completed. The unchanged character converter then hit Blender5's incompatible
FBX API: `use_anim` was no longer an accepted operator argument. Its original
job log and artifact16917570733 remain rejected evidence. Neither converter
arguments nor source/provenance checks were relaxed.

The successor removes cold conversion and general cache restoration from this
verification job. The exact accepted `orom-prepared-assets` artifact16884718147
from successful source16 run49544759209/source1cefb799 is93677679 bytes, SHA256
`0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79`.
Its original provider expiry is2026-12-16 at13:39:35 UTC. Missing/expired/different
metadata or bytes fail; there is no fallback converter or in-place retry.

Only the download step receives the ordinary Actions read token. Permissions
are `contents: read` and `actions: read`; the public artifact/run API paths are
fixed, redirects are HTTPS-only without credential forwarding, and the archive
download has a180-second process/96MiB byte bound. Artifact API rows before and
after download must match exactly, and the source16 run must be its successful
first attempt. Tokens and signed redirect URLs are not written to evidence.

The unchanged helper/test pair comes from8e26cc46974baef4148b99182d6cc3202b267a37:
`tools/restore_verified_raw_assets.py` SHA256
`ddddb48cd2b644af94756b99ea12638794b43d57041870f1128d10b9d42a25e9`, and
`tests/test_verified_raw_assets.py` SHA256
`134ce84bf65f46d7ecb8cb92d46dfa69a9d0d4c0056e4ee3db6482a11b2377cf`.
All448 original members and130388726 expanded bytes are bound by the complete
member-inventory SHA256. Exactly94 absent raw inputs are written,136 tracked
entries must already be byte-identical and are left untouched, and218 generated
`.import` sidecars are skipped. No vehicle/goat model from a different candidate
replaces current Git source. Symlinks, traversal, duplicate members, mismatched
metadata, existing raw destinations and partial in-place retries are rejected.

Every selected checkout Git blob/mode is checked immediately before and after
restoration, preserving the existing580-file binding plus the two exact helper
files. Before every later acceptance observation, the controller independently
rechecks the original member inventory, exact missing-input subset and actual
raw hashes against the prepared inventory. Source-before/source-after must
still equal the current full checkout. Fresh import/reimport and settlement
baking remain mandatory; no generated cache is borrowed. Conversion-only
Blender/NumPy/SciPy dependencies are absent from this job; Pillow/PyYAML remain
pinned for the original optical/source verification.

## Required sequential observations

The workflow executes these concrete commands; every attempt directory is
fresh. A failure stops subsequent observations, while the final artifact upload
still preserves complete or partial originals.

```bash
python tools/run_water_air_verification.py --stage source --source-commit "$GITHUB_SHA"
python tools/run_water_air_verification.py --stage prepared --source-commit "$GITHUB_SHA" --godot godot
python tools/run_water_air_verification.py --stage composition --source-commit "$GITHUB_SHA" --godot godot
python tools/test_weather_fog_quality.py --stage native --attempt actions-native --godot godot
python tools/test_water_air_quality.py --stage calibration --attempt actions-calibration --godot godot --local-render
python tools/test_weather_fog_quality.py --stage render --attempt actions-render --godot godot --local-render
python tools/run_water_air_verification.py --stage night-stars --source-commit "$GITHUB_SHA" --godot godot
python tools/run_water_air_verification.py --stage night-deband --source-commit "$GITHUB_SHA" --godot godot
python tools/test_water_air_quality.py --stage profile --attempt actions-profile --godot godot --local-render
python tools/run_water_air_verification.py --stage summary --source-commit "$GITHUB_SHA" --godot godot
```

| Observation | Retained bound | Required evidence |
|---|---|---|
| Native reference composition |15 s child|Original42 checks, exact declared source hashes|
| Native weather |60 s child|Original47 checks|
| New water optical calibration |110 observer /120 wrapper /140 process seconds|32 original synthetic-card images with independent known-colour/ray-distance verification|
| Full weather |540 observer /570 wrapper /600 process seconds|Original131 checks,10 full-scene pairs,14 calibration images, five exact clear guards and real95–205m ray coverage|
| Stars |15 startup /600 child /650 outer seconds|All original42 checks plus the reviewed common-weather checks; five pairs/10 original PNGs|
| Debanding |15 startup /600 child /650 outer seconds|All original58 checks plus common-weather checks;10 pair PNGs,24 motion PNGs, two endpoint PNGs and two60-frame samples|
| New water cost |300 observer /320 wrapper /340 process seconds|Two-view ABBA,480 real uncapped intervals, original resource/identity/pixel guards; actual ratios, no invented speed threshold|

Both Night invocations preserve their exact historical engine arguments; Stars
has `--verbose --display-driver x11`, while Deband does not. Neither has fixed-FPS
or MovieMaker. The display wrapper retains15-second authenticated readiness,
actual600-second child timing and child/server cleanup. The outer controller
retains25-second terminate and5-second kill grace. Each stage records actual
start/end/exit/raw-log hashes; every original native check must pass, including
additional common-weather checks. The historical42/58 are minimum counts,
not a relabelling of a composed observer's actual count.

## Artifact and acceptance limits

One artifact, `orom-water-air-verification`, preserves the workflow source ID,
all full/partial logs and JSON receipts, toolchain/package/backend records,
all declared original PNGs, progress files and before/after input fingerprints.
It is uploaded on failure as well as success, uncompressed, with1-day retention.
The final summary requires all seven observation stages and their independent
controller receipts; workflow green alone is insufficient.

This is exact-candidate Linux software Vulkan validation. It produces no APK,
does not deploy or merge anything, does not replace source16's accepted artifact,
and is not physical Galaxy A35 performance, ordinary gameplay, battery or audio
evidence. The actual shore/continuation/fog and clear/night images still require
direct review. Original rejected local receipts remain unchanged.
