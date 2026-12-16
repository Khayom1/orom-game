# OROM LR‑101 · exact J2 → J1 source compatibility envelope

This is a read-only gate and inventory, not the post-LR‑097 opt-in planner or its rollback tool. It neither places nor imports the packages, edits J1, launches Godot, runs J1 test scripts, nor creates a PR, APK, or workflow run. Success binds source inputs for later review only. **There is no verified current J1 candidate in this handoff.**

## What was verified

- [Owner cut b402a920](https://github.com/Khayom1/orom-game/commit/b402a920d00f62de5029602d6838eff4b93b6097); [published six-lane handoff ab4adf8e](https://github.com/Khayom1/orom-game/commit/ab4adf8eda62fb51d43d907b801464003f9a930b). Exact shadow-free Git parent/head deltas: school LOD **6**, clinic porch **6**, shop edges **7**, civic visuals **9**, house transport **11**, materializer **7**. All **46 additions / 575,822 bytes** are inventoried by exact commit, parent, tree, full path, mode, Git blob, byte count and SHA‑256. The independent family inventory ID is `af6ca6cc48bf9c814611fd72c0f82c876f32487011d770ad06a6d5f0263e56a0`. No overlay dependency.
- Historical public [J1 draft review #90](https://github.com/Khayom1/orom-game/pull/90), commit `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree `c22088d6472efbd1a9651ac522fd330dc6aa524b`, direct parent `1b0cf1f72ecc85d584c7ae139f794431363768fb`, **812 tracked paths**. The exact project and Player blobs match the LR‑097 clinic’s modeled motion inputs. The storefront’s historical capsule input `d8b9732c…` is a different Player blob, not authority for current J1 motion.
- On the matched source, a dry upright capsule is **1.74 m × 0.29 m radius**, takes off at **5.7 m/s** after grounded preparation, and uses **18 m/s² at 60 Hz**. Unobstructed static tick arithmetic from takeoff gives **0.950 m** rise; crown **2.690 m above local takeoff feet** (ticks 19–20; first return at or below takeoff y on tick 39). The separate continuous crown estimate is **2.6425 m**, not an observed tick result. Neither is a native route, a ceiling test at a world coordinate, a wet jump, or a physical-device result.
- The earlier ledger names historical private Git-equivalent tree `2e6aa94fff9b4564c575fc302b00125c340fbe25`. No private object was requested, read, reconstructed, or used as current evidence. The reported #90/Highland/import/headless, checkpoint and private LAN results are historical scoped observations only and are **not** reused as approval, motion verification, or save/device certification here.

## Replay (Python 3.10+ on Linux, local Git, no engine execution)

Point the checker at local, already complete Git objects. Plain paths, abbreviated commits, current branch names, and working-copy bytes cannot stand in for the pinned objects. E.g. the following **one-time read-only upstream fetches** can populate separate local scratch bare databases (no writes to upstream):

```sh
url=https://github.com/Khayom1/orom-game.git
git init --bare "$J2"
git --git-dir="$J2" fetch --no-tags --depth=2 "$url" \
  2cc0f4639cb2e38fb409dfc33747c1585887bdb1 \
  04ad5381a6babcd1660f4a0ce921ead7d085ff93 \
  73964ecaa1b61e0b455eb97cdecd1f9ba12c5100 \
  9cf0e32eb8248aca0c8b9787cc40c34b514e4511 \
  b5a09666331acedc5c156273c289c3320ab1b239 \
  b07e2056efbec859b2d14ca28d576ab3c528f9bf \
  ab4adf8eda62fb51d43d907b801464003f9a930b \
  b402a920d00f62de5029602d6838eff4b93b6097
git init --bare "$J1"
git --git-dir="$J1" fetch --no-tags --depth=1 "$url" b4b69a392ca76e466fcdce5cdce02d6bed38a5a1

python3 -I -B check_compat.py --j2-git-dir "$J2" inventory
python3 -I -B check_compat.py --j2-git-dir "$J2" --j1-git-dir "$J1" historical
python3 -I -B test_compat.py --j2-git-dir "$J2" --public-git-dir "$J1" --scratch "$NEW_SCRATCH"
```

The checker itself uses Git object reads only, verifies object framing and hashes, refuses lazy fetch and replacement refs, and does not read actual personal save data. `inventory` and `historical` exit 0 for **repeatable read-only evidence**, with machine states `HOLD_NO_EXACT_CURRENT_J1_RECEIPT` and `HOLD_HISTORICAL_PUBLIC_COMPARISON_ONLY`. An invalid live invocation exits 2, stderr `HOLD:`, no success JSON. Synthetic controls in `compat-replay.json` use a disposable alternate object database rooted at actual public #90; the format-only ELF sentinel is **not Godot** and is never executed.

## Later J1 handoff (source check only)

1. J1 stays in custody of its candidate objects and engine binary. Select the *current exact commit and tree* via a separate trusted channel, and issue a fresh 64-character hex challenge. The checker requires original **first-parent ancestry to exact public #90** and the complete local object chain to prove it. A source transplant/reparenting needs separate review. #90 itself, a copy of its historical tree, and the historical private tree are ineligible as current inputs.
2. J1 supplies a normalized source-check receipt. `draft-receipt` takes the same commit/tree/challenge/engine flags as below, without `--receipt` or `--trusted-receipt-sha256`. It emits an **unsigned draft envelope**, not external approval. After J1 independently checks the reported engine and source identities, use only the inner `unsigned_receipt_candidate` record serialized identically by `canonical()` (ASCII JSON, sorted keys, 2-space indentation, final LF). The approved receipt SHA‑256 must come independently from J1, not from the same untrusted receipt or a SHA generated by the recipient and returned to themselves. The digest and challenge bind bytes and this review exchange; they are not a cryptographic signature and do not authenticate J1 on their own. Keep any private artifacts/results in J1 custody.
3. Run `check` below. The candidate’s byte IDs, exact serialized tree/path inventory, challenge, six-package family inventory, and binding scopes must all agree. The engine bytes are pinned to the externally supplied receipt (Linux x86_64 ELF; reported version `4.6.3.stable.official.7d41c59c4`), **not executed** or independently vendor-certified by this tool. Godot 4.5.1 and other engine versions are not interchangeable with this pinned #90 comparator. CI statuses, equivalent-looking paths, source16 results, old snapshot claims, and stale/different commit receipts never substitute for these checks.

```sh
python3 -I -B check_compat.py \
  --j2-git-dir "$J2" --j1-git-dir "$J1" \
  --commit "$CURRENT_FULL_COMMIT" --tree "$CURRENT_FULL_TREE" \
  --challenge "$FRESH_CHALLENGE" --engine-file "$J1_APPROVED_BIN" \
  --receipt "$J1_RECEIPT" --trusted-receipt-sha256 "$J1_PIN_FROM_SEPARATE_CHANNEL" check
```

Player/control/swim-project motion inputs must still be byte exact. The checker separately binds collision, LOD, loose-item and vehicle pickup, Main, LAN and checkpoint source paths. Other groups changed from the public baseline return `EXACT_SOURCE_BOUND_CONTEXT_REVIEW_REQUIRED`, not compatibility approval; unchanged groups return `EXACT_SOURCE_BOUND_NATIVE_HOLD`. For each J2 package the candidate must contain either no expected package paths or one complete byte-exact package. Partial packages, sibling additions to an exact package directory, case aliases, executable/symlink substitutions, and mismatched blobs are refused. Any tracked leaf or case-equivalent alias obstructing an expected package **or any ancestor** is refused even when the package otherwise appears absent. No link is followed, and unrelated entries under an exact canonical ancestor remain allowed. Complete evidence in a source directory is not activation. No environment-specific tree is silently “fixed.”

**Still gated:** exact native import/placement, supported approaches, collision continuity, full-frustum and occupied LOD behavior, pickup/ownership, checkpoint and old saves, actual LAN, rendered streaming, physical A35 inputs/frame time, signed APK and release. A future J1 runtime decision consumes stronger independent live evidence, not this source binding.
