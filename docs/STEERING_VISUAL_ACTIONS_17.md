# Frozen steering visual verification on a standard public runner

## Source, purpose and present status

This support branch verifies product candidate
`630b799db7b5f894a378be0904af00b847ecbcd5`, tree
`dd907a8f6200423f1621efd21f8974e2c09bd425`, with all **656 candidate tracked files unchanged**.
This product successor descends from the original steering candidate
`92e65f50c2dd23e210076b4cf5212e50c81363fc` and changes only the SUV size/hash row
in `assets/settlement/manifest.json`; every other655 tracked file remains byte-identical.
The repaired SUV itself and all runtime, QA, generators, licenses and checkers are unchanged.
The verification commit adds only its workflow, controller, the already reviewed owned-display
helper, the reusable raw-asset restore helper, two Python test files and this document.
The admission controller records the **candidate commit** separately from the **verification
commit** and actual Actions run ID. It rejects any modified, removed or renamed candidate file.

The candidate fixes driving-only hand orientation and actual weighted-skin contact, then repairs
the two visible twisted rim faces through a reversible indices/normals successor. The existing
rim position accessor, every preceding binary byte, wheel radius, tube radius, pivots, cabin,
seats, collision and non-driving poses remain as documented in the candidate's own proofs.
The wrapper does not change that product or the native acceptance thresholds.

**This corrected-source verification is UNRUN at publication.** The original cloud run
failed during a provenance gate, before import, native gameplay or rendering. The original
Python verifier and ZIP fixtures passed; those checks do not establish native parsing,
rendering or natural-looking hands. The earlier local original92e65 native gates passed
**120/120 actual skin/rim checks** and **90/90 retained steering checks**, following the
actual48-resource bake. These historical results remain attributed to their original source.
The later local six-view observer was killed by signal9 after **234.516099 seconds**, before its
285-second child bound. It produced only two early context/seat checks, no final23-check report
and no first image. Its source, inputs and owned-process cleanup were preserved. The kill's
origin is unknown; neither an out-of-memory cause nor a product render success is asserted.

The preserved local packets are separate evidence:

| Packet | Bytes | SHA256 |
| --- | ---: | --- |
| Serial import and original texture check | 328,523 | `794c1964a1d5dec114d9107215a7cd17efdf2dcdd24d137beb9d35e6ee5a60e0` |
| Actual bake48 and native120/90 | 1,060,607 | `c7abfc910f724f98a2d5640579a668f9b84424c1193659745b1e5ab1d4a2ff80` |
| Rejected local six-view SIGKILL | 263,944 | `1ee3c9e1a8a430299deca245177e21e31e8fa12a350f4cdfbc5ed89e84cca109` |

## Original cloud failure and exact metadata successor

The actual first push run [49624014041](https://github.com/Khayom1/orom-game/actions/runs/49624014041),
job `152826736309`, used verification commit `cddeaa978a3a371f2eb9d9deada0310a1285d3b2`.
It completed with failure on2026-12-15 at19:12:28UTC. Its78 Python checks passed in1.996s.
The original raw restore also passed:94 missing raw inputs,136 byte-identical tracked
members and218 skipped import sidecars. The phone provenance checker passed24 files.
Then the unchanged settlement checker refused the stale SUV record. This was a successful
integrity rejection, not a raw-restore or engine-render failure.

| Original settlement record | Repaired SUV bytes already in92e65 |
| --- | --- |
| 2,194,248 bytes | 2,206,064 bytes |
| `b9003570609deee6ba07519b271750e43eb48158aa8fb7d473ef1fb429f1f10b` | `f7d525306d492b1c8fb1d92a19ef58d99ef105fb51a5bc1930a5b7ffb6966773` |

Only those two metadata values are corrected in630b. The original nine downstream
phone/settlement/rural/vehicle/fauna/audio/cabin/rim provenance checks all pass against the
corrected product tree. No checker, license, source identity, generated model, admission
threshold or native time bound is relaxed. Neither this settlement manifest nor the SUV is
present in the old raw ZIP, so its136 tracked-member equality requirement remains unchanged.

Original failure artifact `16919866474` has731,275 bytes and SHA256
`cebc8aeb5144fc9e09ec304e41d8fa8db4c4e0258ca01dd03d291f56f29b823c`.
All21 original members and the complete160,110-byte job log (SHA256
`33f3e89768a4454a91a517b1a6340cf43f919ccd6226726013acfdb427c0073e`) were preserved.
The durable failure bundle has489,246 bytes and SHA256
`e2b3719364b9a436d1319eeca1599e02574aa1db38e74a7c08e6dc80a6934577`.
It includes the original provider ZIP without modification, every original member, metadata,
full log, inventories and diagnosis. The engine version command ran during setup, but all
editor/import/bake/native120/native90/six-view/thirteen-view/movie phases were skipped.
No new native, image, movie, audio, Android or device-performance acceptance follows from it.

The successor retains originalcdde as an ancestor and pins the separately published630b
product commit/tree. Its delta relative to630b is still exactly the same seven support
additions. A new reserved-ref push remains a separate lead decision after source review;
there is no retry of the failed run and no automatic second push.

## Admission and cost boundaries

The review branch is `quality/orom-steering-visual-verification`. It does not match the new
workflow's trigger. After reviewing the final seven-file support delta, the lead alone may
advance the existing `verification/orom-steering-visual-run` ref from original
`cddeaa978a3a371f2eb9d9deada0310a1285d3b2` to the reviewed descendant with a normal
fast-forward. The original failed run/ref is never force-replaced or relabeled. The workflow accepts
only a public `Khayom1/orom-game` repository, that exact ref and run attempt1. It has no
`workflow_dispatch`, PR, main or feature trigger, and no APK/export/signing step.

The runner is ordinary **`ubuntu-24.04`**, not a larger or paid runner. Pinning the standard
distribution also avoids the observed `ubuntu-latest` transition to Ubuntu26/Blender5, where
the original cold converter's FBX operator rejected `use_anim`. The job has a55-minute outer
cap and uploads both successful and failed evidence for **one day**, without automatic retries
or cache writes. It records actual package versions, guest-visible memory and the rendering
backend; no capacity, Samsung A35, thermal or frame-rate claim is inferred from the runner label.

Permissions are only `contents: read` and `actions: read`. The latter permits reading the
original accepted run's asset artifact. Checkout credentials are not retained. The token exists
only in the download step, is never printed, and is not placed in any receipt. HTTPS curl
redirects use normal cross-origin Authorization removal; `--location-trusted` is prohibited.
Metadata requests are bounded30 seconds, and the ZIP request180 seconds/96MiB.

## Immutable licensed raw assets instead of a new conversion

The shared [restore helper](../tools/restore_verified_raw_assets.py) accepts an already-downloaded
archive and unchanged raw provider metadata. It does no network operation and accepts no token.
Its selected source is the actual successful first attempt of source16:

| Identity | Exact value |
| --- | --- |
| Repository ID | `1496545339` |
| Original run | `49544759209` |
| Original source | `1cefb799ad4b6519b02ead0aded31d546c5cdf31` |
| Artifact | `16884718147`, `orom-prepared-assets` |
| ZIP bytes | `93677679` |
| ZIP SHA256 | `0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79` |
| Original member inventory SHA256 | `84d0974c29eecd1f657d1121f73279cf3287a3348451a808b1b12a7c46b5962a` |
| Expanded bytes / members | `130388726` / `448` |
| Provider expiry observed at preparation | `2026-12-16T13:39:35Z` |

The member inventory hash is SHA256 of sorted, compact JSON mapping each original archive
member to its exact `bytes` and `sha256`. Before the first write, the helper validates the
complete ZIP SHA, entry count, size bounds, paths, uniqueness, every CRC and every member hash.
It rejects encryption, symlinks/special objects, traversal, ambiguous paths and expansion limits.
All **136 tracked asset members must match the chosen checkout byte-for-byte**. They are
compared, never overwritten. All **218 old generated `.import` sidecars are skipped**. Exactly
**94 absent raw inputs** are created as real private files using exclusive creation, with hashes
checked after writing. Existing raw destinations are refused, even if identical: a partial failed
restore cannot be silently retried in place. Any candidate that intentionally differs in a tracked
archive member must be reviewed separately; this helper does not grant an exception.

The exact original sparrow is1,830,568 bytes with SHA256
`7bd8f525bf536c04af10efda8d18f9132fb1d7a0772d8c967e2003d0a3fca947`, matching the tracked
manifest. The source16 character player hash is
`9164a3a41b60a4abbf3f8777f07b953f721d250a26ff1de95cba00f5b4b8cb76`; its arms hash is
`7027587b9eb0dbf989b21aab5ae101ce45455adafd2341ac07d62af33ff721b8`. These are the actual
raw inputs used by the local accepted native oracle. New candidate SUV/pickup/goat model bytes
remain supplied by Git; this artifact does not overwrite them. No old imported SCN, shader cache
or baked resource is restored. No fresh character or wildlife Blender conversion runs.

The actual distro Blender Python still has an explicit `python3-numpy` dependency and an
`import numpy` preflight, separate from setup-python's pip environment. This records the
observed interpreter distinction without claiming that a new conversion produced the assets.

Reusable invocation, after bounded metadata and ZIP download:

```sh
python tools/restore_verified_raw_assets.py \
  --repo . --checkout-commit "$GITHUB_SHA" \
  --archive "$RUNNER_TEMP/steering-original-assets/prepared.zip" \
  --artifact-before build/steering-visual-verification/provider-artifact-before.json \
  --artifact-after build/steering-visual-verification/provider-artifact-after.json \
  --run-proof build/steering-visual-verification/provider-run.json \
  --output build/steering-visual-verification/raw-assets
```

It emits `receipt.json`, complete Git `source-before.json` and `source-after.json`, the original
member inventory, the complete extraction plan and `raw-inputs.json`. The receipt distinguishes
the original artifact source from the current checkout and records failure/partial ownership
without deleting prior evidence. Expired or unavailable original artifacts fail the job; there is
no fallback to a mutable cache or another build relabelled as source16.

## Fresh import and original native/render sequence

The official Godot archive and executable are both independently pinned:

- Archive SHA256: `d0bc2113065e481c9c2c2b2c37daa4e8be3fe9e27f0ab9ab0b6096e9a37907f3`.
- Executable SHA256: `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
- Release: `4.6.3-stable`; the original release SHA512 checksum line is also retained.

`build/.gdignore` exists before the first editor scan. The first import requires an empty owned
import cache, generated sidecars and baked directory. Original `configure_imports.py` and the
cabin atlas mipmap configuration run between imports. The configured reimport alone uses the
same documented transient serial setting as the successful local preparation:

```ini
[editor]
import/use_multiple_threads=false
```

These exact43 bytes have SHA256
`b8faf8c176a1a56ff7f42a6e34f84e1c20bcc630cdb4142a9794ad549c3383a1`.
Preexisting `override.cfg` is refused. The finally path removes only the created inode with the
same exact bytes; replacement or mutation fails instead of deleting somebody else's settings.
The runtime value is source-backed but not directly queried, and total process thread count is
not presented as importer parallelism. All tracked source and raw inputs must stay unchanged.

| Stage | Actual command/script | Preserved bound and admission |
| --- | --- | --- |
| First import | Headless official engine, Dummy audio, Mobile import | 300s child,30s termination,5s kill; fresh owned cache |
| Configure | Original import script and cabin atlas `--configure-import` | 30s each; only generated sidecars may change |
| Configured reimport | Same original import command | 300s child,30s termination,5s kill; exact owned serial override |
| Texture cache | Original `check_texture_cache.py` | 30s; real GST2 headers and hashes |
| Settlement bake | Original `tools/bake_settlements.gd` | 300s child,30s termination,5s kill; exactly48 actual outputs and generator hashes |
| Actual skin/rim | `qa/steering_grip_quality_test.gd` | 120s, fixed60; original120 checks |
| Retained steering | `qa/steering_quality_contacts.gd` | 120s, fixed60; original90 checks |
| Original cabin | Unchanged `qa/cabin_quality_capture.gd` | 300s outer/285s owned child; original23 checks, six PNGs, no fixed FPS |
| Additive observer | `qa/steering_grip_quality_capture.gd` extending the exact published seven-view observer | Separate300s outer/285s owned child; original seven then six close views, all original and added checks |
| Original movie audit | ffprobe decodes the produced AVI | 60s; actual dimensions, MJPEG,20/1 cadence, decoded frames and original teardown |

The two Mobile phases use the unchanged reviewed authenticated Xorg wrapper, SHA256
`cff1377990e80717194ad4f70e25be5b8f2ec735571a7abe1b88bcd0d8b81f13` and exact existing
display CONFIG source SHA256 `05b559705f4fc9004157e7cf94a5c505dca823b2b63f67968f7828afe84602ef`.
Each phase has a fresh display, 15-second display startup limit and the original cleanup
allowance. Receipts require actual child/display exit, reaping and authority-file removal.
Godot errors and leaks are scanned in actual child logs. Xorg's optional input-module notices
are retained but are not misclassified as Godot errors; display acceptance still requires its
original authenticated readiness and cleanup proof.

The outer controller registers each real `Popen` child before delivering a pending TERM/INT
to Python. It never blocks the operating-system signal mask inherited by the child. Its
ancestry inventory binds PID and kernel start time, then tracks only descendants of that
registered child, including the display helper's separately sessioned Xorg and engine.
Before sending termination, it briefly stops its still-live wrapper group, reads its final
descendants and continues it immediately so its original finally path can run. All proven
groups share the existing termination/kill budget. A failed final inventory is retained as
a failure and does not skip release of already identified groups. An unrelated process is
never selected from a global name match. This is owned-process release evidence, not a
claim that every process on the host was visible.

Each invocation writes a failed `.process.json` receipt before launch, during release and
before log hashing. Stage receipts likewise remain failed through final source/raw/import
validation. TERM/INT during a long final input read immediately retains the actual phase
and incomplete-validation status, then returns failure without waiting for that read.
Independent temporary files prevent a signal handler from colliding with an interrupted
receipt write. Successful exit and all complete checks are required before acceptance.

The completed local Python validation ran **78 tests**: the raw-asset adversarial suite,
controller/workflow fixtures, original reversible rim checks and unchanged capture-scope
checks. It includes real OS TERM/INT during synthetic final hashing, a signal between an
actual Python `Popen` and caller assignment, two detached Python children plus an unrelated
surviving witness, and a failed final ancestry read after the real STOP. These process
fixtures run Python only. They do not start Godot, Xorg, an importer, a renderer or an
encoder, and do not replace the original native/render gates. Initial local test attempts
failed because the sparse checkout omitted tracked QA/assets and an older immutable Git
object; those failures were retained before materializing/fetching the required original
bytes. No original assertion was weakened.

The actual installed64-bit lavapipe ICD is selected explicitly. Only its library path is resolved
to an absolute installed file; original/resolved JSON and all resolved linked-library hashes are
recorded. They must remain unchanged during observations. This is software Mobile/Vulkan
verification, with Dummy audio; it certifies neither physical-device speed nor audible quality.

The additive movie uses fixed20 only for encoding. Actual sample counters are read from the
observer. No historical219/222 count is imposed on the longer13-view sequence. The decoded
frame count must match the actual last drawn frame's zero-based index plus the original three
post-report teardown frames. Process intervals may vary according to the retained Godot timer
behavior; cumulative deviation is checked against the existing `0.5/60` bound, not a false
requirement that every process delta equal0.05. `OS.get_cmdline_args()` records the unconsumed
script arguments, while the external receipt independently records the full engine argv.

## Outputs and interpretation

The artifact is `orom-steering-visual-verification`. It includes raw stage logs, complete input
hash inventories, actual process start/end/status/memory observations, original reports, all
19 original PNGs if both phases succeed, and the unmodified additive MovieMaker AVI. It excludes
the downloaded94MiB archive, raw/cache duplication, user data and Git-backed source copies.

The six-view report is `build/cabin-quality-render.json`; the final additive report is
`build/cabin-quality-pose.json`. The two explicit pre-teardown phase reports are
`steering-grip-close-original-seven.json` and `steering-grip-close.json`. They cannot substitute
for the inherited final teardown and successful native exit. Every added still contains actual
weighted-skin versus actual imported rim measurements; the final source maps include their
skin helper, original observer, oracle and current model hashes.

`summary.json` can establish that the technical sequence completed for those exact bytes.
It deliberately leaves `visual_acceptance` null until a reviewer opens the original views and
movie. Original wrist/contact tests do not by themselves establish believable palms or fingers.
The new close views have no invented historical counterparts. The old rim/hand images and
all prior parser, parity and SIGKILL failures remain separate evidence rather than being
renamed as this candidate's result.

## Actual e282 Actions failure and the current-step environment correction

The root-authorized QUALITY049 push ran exact verification commit
`e282548e4d4a5e09a9957e8c03ffab9a105d22c5` in Actions run `49627505121`, job
`152839249103`, attempt1. Its product is exact `630b799db7b5f894a378be0904af00b847ecbcd5`.
This attempt failed and has no visual acceptance. Its original evidence remains intact:

| Original evidence | Identity |
| --- | --- |
| Provider artifact | `16921666380`,4,966,611 bytes,SHA256 `15f9c931c91ea771c2c960a93d88ca81216fc6651d668ac46746d8c7a8805cf7` |
| Original members | 70, retained with their paths, sizes and byte hashes |
| Complete raw job log | 169,483 bytes,SHA256 `b0521dd856146721eeb40d4acc2fccac38d7580e28bd3c34c21ae77edff21683` |
| Durable failure bundle | `OROM-Steering-CI-e282-49627505121-Original-Failure.zip`,3,155,623 bytes,SHA256 `6de7a48400259b7093a8fc8cef08789e72a0e7fc41ade0da14e9c1cdcdd3bc6f` |
| Durable file identifier | `libfile_c6b80fabf79881919be2c9ee8250f444` |

The actual source binding and78 required Python tests passed. Original raw restoration and
all9 downstream provenance commands passed. Fresh initial import, configuration and reimport,
217 imported-texture header checks, and the48-mesh bake with actual body validation passed.
The backend selector then resolved the actual installed64-bit `libvulkan_lvp.so`, validated
its ELF header, wrote the original/resolved ICD files and recorded their byte hashes. The
prepared controller immediately failed with `ValueError: One explicit Vulkan ICD is required`.
Actual skin120, steering90, six-view, thirteen-view and movie phases were skipped.

The cause is confined to the workflow's environment transfer. The selector appended
`VK_ICD_FILENAMES` and `LIBGL_ALWAYS_SOFTWARE` to `GITHUB_ENV`; the prepared controller runs
later in that **same shell step**, before Actions applies that file to subsequent steps.
The correction exports those exact two values in the current shell after the selector
finishes. The selected path is quoted and remains the same recorded
`build/steering-visual-verification/runner-lavapipe.json`. The existing `GITHUB_ENV` write is
retained for all later steps. The strict selector, single-ICD requirement, library validation,
controller, display ownership helper, source checks and original process limits are unchanged.

Three new focused regressions execute the actual workflow's post-selection shell, including
its prepared-controller pipeline, with a clearly synthetic environment-only Python probe.
They do not start an engine or Vulkan. The actual corrected shell passes with an otherwise
unset Vulkan environment and a workspace path containing spaces, and replaces deliberately
stale inherited driver/software values with the selected values. The byte-original e282
workflow suffix, read from its immutable Git commit, fails the same probe even when the
environment file already contains the correct values. These three tests passed in0.191s.
No original test or failure gate was removed or weakened, and the old failure is not counted
as candidate success. The required full suite remains in the next authorized Actions job.

At source review, the corrected workflow has **not run in Actions**. It requires a separate
root-reviewed normal ref update; there is no automatic retry. All native, rendered image,
movie, visual-quality, Android and physical-device acceptance remains pending for that run.

## Actual2c83 failure: process load addresses are not immutable file identity

The root subsequently advanced the reserved ref to
`2c83b287c65c70ead07fb55dfc8a494a95341d21`. Its one actual push run `49631279601`,
job `152852736247`, attempt1, completed with failure at19:48:31 UTC on2026-12-15.
The81 required Python tests, raw/provenance gates, fresh import/configuration/reimport,
217 texture headers and48-mesh bake passed. Current-step Vulkan selection was present,
and the prepared stage body completed. Its final comparison failed with
`Prepared input or backend changed during observation`. All native/image/movie gates
were skipped, so this attempt has no rendered acceptance.

| Original evidence | Identity |
| --- | --- |
| Provider artifact | `16923481097`,5,759,284 bytes,SHA256 `b2f266d9e7eeb567110e97171f7fca1b782ff3c7c75b36c6bc99d5c112ec4da4` |
| Original members | 72, including both complete prepared input snapshots |
| Complete raw job log | 172,012 bytes,SHA256 `a38b53753671108b268e4e18fdbae2aeed37cc8e39ad832c903731cebd0877d4` |
| Durable bundle | `OROM-Steering-CI-2c83-49631279601-Original-Failure.zip`,3,661,342 bytes,SHA256 `3d74fd852d957f83f7071e7883fe1ff2297f5785d2b1d1a3115547d70f68081e` |
| Durable file identifier | `libfile_6e8ec66a89b88191840542165902b5d0` |

Direct recursive comparison of the original snapshots shows exactly one changed field:
`backend.ldd`. Every source, raw asset, import sidecar, imported resource, bake, engine,
ICD and all32 library byte/hash records are identical. Each of the32 `ldd` lines has a
different final hexadecimal process load address. The original controller compared that
raw process-specific output as though it were immutable file identity.

`comparable_inputs()` now makes a separate comparison view that replaces only a final,
whitespace-preceded `(0x...)` address token of at most16 hexadecimal digits on an `ldd`
line. Every dependency name, resolved path, ordering and all other fields retain their
original equality checks. Both complete input snapshots still retain the unmodified raw
`ldd` strings. Missing dependencies, new dependencies, changed filenames, library sizes
or hashes, the selected ICD, software setting and all product inputs remain failures.
The selector, ownership/release controller, display helper and original time bounds are
unchanged. No native input or source hash is removed from admission.

Three new focused tests passed in0.003s. The positive witness contains both exact original
32-line `ldd` outputs and demonstrates that the old comparison fails while the corrected
comparison accepts their identical file identity without rewriting either raw record.
Sixteen independent mutation cases still fail, including dependency names/paths and all
other input categories. Additional controls reject address-like filename text, oversized
hexadecimal tokens and changed address-like text outside the backend field. A separate
read-only check applies the same comparison to both complete original snapshots.
The complete required suite of84 original and additive Python tests subsequently passed
in3.523s. Its real process fixtures launch Python only, without Godot or a renderer.

The successor is source-only at this checkpoint. No rerun or fresh native/render phase
has occurred, and neither the failure nor these Python regressions establish visual or
physical-device acceptance. Original failed artifacts remain separate from any future run.
