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
