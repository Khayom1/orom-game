# Parallel helper CI policy

Source examined: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`, `.github/workflows/android.yml`.
Push filters: main and feature/orom-sarband only.
Pull-request trigger: unfiltered. Its job guard avoids only the identical same-repository feature/orom-sarband PR job; a parallel helper PR would otherwise execute both full Android and24-minute soak jobs.

To keep the active exact-source delivery intact, **meaningful helper branch commits use [skip ci]** before opening/synchronizing a Draft PR against feature/orom-sarband. This is intentional suppression of redundant unintegrated helper builds. It is not a passing gate, not permission to omit scoped native/play/render/profile tests and not permission to edit/delete any existing test. No empty skip commit.

GitHub documents that commit-message skips apply to push and pull_request and leave required checks pending:
https://docs.github.com/en/actions/how-tos/manage-workflow-runs/skip-workflow-runs

Helpers must inspect HEAD message and current workflow before each PR action. If new workflows make the policy insufficient, report it; do not silently change workflow permissions or bypass a required approval. No pull_request_target trigger exists in the examined workflow.

The lead preserves source16 delivery, reviews scoped evidence, then creates a real integration commit **without any skip marker** and runs the full unchanged combined-source gates. Never merge a skipped helper PR as a substitute for combined Android acceptance. Do not cherry-pick a helper's skip marker into the final feature commit; use reviewed patches/no-commit integration and a fresh meaningful integration message.

No new scope-only CI workflow is enabled by this preparation. Helpers initialize and use supported existing direct runtimes; if a native runtime is genuinely unavailable, preserve code as unverified and request a specific bounded scoped run through the lead, never fabricate acceptance or launch a duplicate APK/soak.


## Lead-approved scoped verification after local resource failures

2026-12-15 18:34 UTC: LEAD-QUALITY-035 explicitly authorizes one reviewed public standard `ubuntu-latest` water/weather/Night verification, exact `48f06b2a11a33928459d7ab2735b1487aed89d27` on `verification/orom-water-air-run`. Actual run49616079703 started18:32:17. Workflow has read-only contents permission, no APK/export/deploy/signing, no cache-save and one-day evidence retention. Its five support additions are bound to candidate810c; all original observers remain. This specific source-reviewed exception replaces no Android/soak gate and grants no blanket helper-run permission. Further resource alternatives need concrete root review within existing owner authorization, not a new owner permission request.

Update18:34: water run49616079703 failed during cold asset preparation before native/render. Actual distro Blender glTF importer lacked its own Python NumPy; setup-python pip NumPy is a separate interpreter. Original failure artifact/logs preserved. Root authorized a minimal distro dependency plus real Blender import preflight successor for review, not an unreviewed retry or gate relaxation.


## 2026-12-15 18:53:58 UTC — exact raw-input successor and separate reviews

Both48f andeec setup failures are durably retained. Root revieweddf5a690e39b66bb8ee2a9348ca9bf1b97f73456f and fast-forwarded only the water reserved ref underQUALITY038. Actualrun49619619927 is running. This exact successor uses a public source16 artifact with fixed provider IDs/source/size/SHA/member inventory/CRC, restores only94 absent raw files, leaves136 tracked members untouched and skips218 old import sidecars. All imports/bake and native observers remain fresh. Permissions: contents/read and actions/read; token scoped to the bounded HTTPS download step, no cross-host credential forwarding,1-day artifacts, no APK/export or paid/larger runner.

The separate review branches quality/orom-render-budget-verification and quality/orom-steering-visual-verification may contain concrete frozen-observer wrappers using the same raw helper. Their execution refs remain root-only after independent review of exact source/inputs/bounds/failure retention. Review publication or Python tests are not native acceptance or automatic launch permission. Public standard cloud verification does not relax local engine coordination or combined Android/soak acceptance.


## 2026-12-15 19:11 UTC — retained actual failures and reviewed hosted observations

Waterdf5 run49619619927 completed130/131weatherchecks after42+47+69success. Its strictclearwater guard differs byexactly1redLSB atonepixel; source582/66PNG/logs preserved inlibfile_42fbf2609ee48191a71a2118f227907f. Night/ABBA skipped. Originalguards remain unchanged. A reviewed uniformclearpath successor is source-only until newexactcandidate/tree/supportadmission andfreshrootGO; no retry oftheoldcommit.

Render a34ca550/tree424ac538 passedfull677source/130Python; reservedrefverification/orom-render-budget-run created once, actual49622827512 nowruns originalnativepolicy/ABBA afterfreshraw/import/bake/backend. Original600/660+5,90readiness,480intervals/8PNGs retained. Correctedinterruptionreceipts neverconvert incompletefinalhashing intopass. Steering cddeaa978a3a371f2eb9d9deada0310a1285d3b2/tree512bb44f passedfull663source/78Python and completeindependentreview; reservedverification/orom-steering-visual-run created once. Its120skin/90steering, original6then13Mobileviews/actualMovieMaker and300/285+15bounds remain. Technicalworkflowpass stillrequiresoriginalartifact/image/movie review. Bothpublicstandardubuntu-24.04 only; no paidrunner/APK/signing/export/cache-save. All oldfailedattempts retained.

Exactoriginalsource16assetZIP is nowdurable libfile_69745f4d17c08191b76676083d7f050a,93677679B/SHA0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79. Currentworkflows stillrequireoriginalproviderbefore/after metadata and94/136/218memberchecks, no automaticLibraryfallback. Preservation does not confer currentcandidateacceptance. Localenginecoordination remains separate fromcloudjobs; no softwareVulkan/A35equivalence.


### 2026-12-15 19:35 UTC checkpoint

QUALITY051 is the sole local native grant: internalrender_ci, originalcombineda49 courtesy,205/220/280+5, ending19:40 or actualearlier release. Phone050 pair stopped after BEFORE six realstatefailures plus one SceneTreeTimer leak; noAFTER, noautomaticretry. Source16originalcourtesy actual233checks passed andretired19:28:25.922638. Rootstream ecb3 nativepair and helpers02Mobile/03mesh/03world/04perception requirefresh grants. Public waterc9f completed alloriginalgates success; steeringe282 run49627505121 independentpublicoriginalacceptanceactive. Originalrendera34 second90sreadinessfailure retained; notimeoutweakening. Inbox927041 unchanged through28; noLIVEbranchmerge, noAPK17untilintegratedgates.

Update19:36UTC: QUALITY051 refused beforelaunch because284.202sremaining<280+5; sameoneattemptwindowextendedexplicitlyby051Ato19:45. No native was run under the refused window. Publicsteeringe282 actualbackendselectionfailure afterallimport/bake/provenancePASS, beforeanynative/render; preservedandunderreview.


### 2026-12-15 20:05:04 UTC — exact successors and current local allocation

QUALITY060/comment7748051611 advanced only the reserved steering ref to f9c9586 and render ref to99d6fe8. Actual public runs49634274113/49634283225 are active, no result inferred. Their original boundaries and entire native/image/movie/profile gates are retained. Steering normalizes only volatile terminal ldd addresses in a comparison copy and retains raw receipts; render admits only the exact owned manifest SHA after retaining the preimport failure and intermediate local admission refusal. Source-only132/84 checks are not rendering acceptance. No APK/export/signing/main/shipping action from these workflows.

Current local allocation is QUALITY061 externalFauna original MOTION only,20:01:35–20:07UTC or actual earlier release,90native/125admission/5cleanup. Terrain059 mesh17/17 retired19:58:15.432021 and Phone058 diagnostic retired19:55:44.283604. All other local native/editor/import/render work remains held until a fresh named grant and observed retirement. Original052 pairedstream12+12 and054stream43 passed separately;053baselineleak remains failure and058diagnostic remains nonaccepted. New3fb ownedTimer candidate-only original33 phase is queued. No run repeats without an actual concrete fix/review; no gate is weakened.

Actual update 2026-12-15 20:07:33 UTC: Fauna06112/12 and Phone06233/33 completed and released; no local allocation remains from either. Steeringf9c passed prepared/native120+90 and original6view23 is in progress, not yet accepted. Render99d6 run49634283225 passed original70native but stopped before full-main launch on xdpyinfo readiness; no screenshots/intervals or render acceptance. Original failure retained; new startup fix requires separate root review.
