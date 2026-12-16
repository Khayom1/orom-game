# LR-124 · Synthetic Continue and interaction verification

**Real Continue stays held.** This package contains test code, not an OROM UI,
checkpoint reader, receiver, router, writer, migration or native startup path.
It never opens a user save or calls game, world, asset or device APIs. A successful
mock case returns only `mock_preview_only`, with `nativeContinue=false`,
`forwarded=false`, `performed=false`, and zero writes.

## Exclusive derivative and immutable inputs

This is the accepted derivative for `LR-103/113-A/124-J4-CONTINUE-VERIFY`, not
a transfer of J2 rules, native/runtime authority or its published branches.
J2's offer [21825781](https://github.com/Khayom1/orom-game/commit/218257810d4cef564776dc250cfce616b321d545),
allowlist blob `90b5e24ff4017e2deac5007f9ccb12d89c6d54f2`, records zero J2
writers on the released additive prefixes and no runtime authority.

- [24e8d79a](https://github.com/Khayom1/orom-game/commit/24e8d79a49f5cec8d5fde2e818096d54e4fc641b),
  tree `4a1eb1ee481713e42ed033713f8db5ed23356469`: only the published
  Continue v3 output receipt is consumed. Five dry pose/route results and
  18 rows of signed-zero outcomes are source observations, not restore approvals.
  The test traverses 180 published row/token pairs without decoding a checkpoint
  or recomputing geometry or float rounding.
- [dce065af](https://github.com/Khayom1/orom-game/commit/dce065afee3012dab07b7e7f8c3379de5d246973),
  tree `cc91b7b879235c7e4997c736f3f1bbbf1139ebb0`: only the New-only
  source/peer receipts are consumed. The independent physical source assembly
  is not engine execution; receipt says Continue terminally held and no writer.
- [J4-016](https://github.com/Khayom1/orom-game/commit/de69c21f8853da2f93b0e61360697b8855ff625f)
  contributes exact in-memory recovery UX via Node, not a second save UX.
  [Edge contract](https://github.com/Khayom1/orom-game/commit/af0fcbc51921f78c17ecf17197c6fff4ffc6f967)
  and [touch probe](https://github.com/Khayom1/orom-game/commit/16cd6348667a25aecfeb328b765efb511df30a8c)
  provide origin semantics and exact native isolated probe behavior.
- [J2 receiver guidance](https://github.com/Khayom1/orom-game/blob/0a5a9d6359430001f5cda368813d9deb4d3b7c1a/docs/evidence/lr053-rural-assets/asset-pack/lr103/solo-receiver-v2.1/game/lr103_solo/solo_receiver.gd#L336-L387)
  is read-only rationale for separate admission, menu, sink and live guard
  scalars. No J2 arbiter/receiver code is loaded or reimplemented in this
  derivative. It does not duplicate active J2 provenance or physical proofs.

## What regresses

| Case | Expected outcome |
| --- | --- |
| Dry fit, route source cue, signed-zero match, arbitrary Boolean-like input, or positive-looking receipt | Not admission. Exact source remains authoritative only about its own scope. |
| Admission-like scalar without exact menu acknowledgement, sink/drain, live external guard or held writer | Keep the mock route held. No queued event becomes current just because admission appears. |
| Input without original contact/serial/attempt/epoch, or old input after opening, new attempt, cancellation or viewport/focus revocation | Deny. A retained original stamp is necessary. The negative witness shows relabeling an old Up at delivery could mimic a local tap; it is not reliable event provenance. |
| Timeout, explicit retry/cancel, inspection of older backup, or synthetic playing display | Keep source held; preserve the fixture's prior state. A new frame equal in appearance is not the original in-flight frame. |
| Critical prompt pending when guard expires, then late affirmative | Retire the old prompt; it cannot answer a later one. Only a distinct fresh mock prompt can produce an inert preview. |

The authority Booleans and tickets are test doubles only, not a description of
how to obtain approval. The published probe is a fixture. Compatibility with
real targets, event order, UI or gesture behavior remains unproven.

## Replay

Python 3, local Node.js, and the already installed Godot package are required.
From package/repository root:

    sha256sum -c docs/evidence/jarvis4/lr124-continue-regression-verification/SHA256SUMS
    python3 tests/jarvis4/lr124-continue-regression-verification/run_verification.py --repo <checkout-containing-exact-git-objects>

If the public objects are already available as detached blobs rather than a
checkout, use `--sources <directory>` with the flat filenames in
`published-inputs.json`. In either mode the runner verifies each exact Git blob
before copying it to disposable XDG/home/project storage; the repo mode also
checks the two released J2 trees. It does not fetch/download and does not run
any stock or J2 scene. Only set `GODOT` to an already available executable.

Author replay on 2026-12-16 UTC: **Node 24.24.0, 310 assertions**; **Godot
4.8.stable.official.6b1d9928d headless, 22 assertions**. The native count
is from a separate probe over synthetic records, not native Continue
or end-to-end game behavior. Separately discarded variants failed when a
truthy source value was allowed to stand in for admission, an old UI frame
was accepted, original edge matching was skipped, or immutable authority
evidence was ignored. Changing one byte of the pose evidence failed before
either suite ran. The clean replay used `--sources` with exact published blobs.
No 4.6.3, actual saves, rendered/device testing, migration, stock/shared
integration, CI or APK.
