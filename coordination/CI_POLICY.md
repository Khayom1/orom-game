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
