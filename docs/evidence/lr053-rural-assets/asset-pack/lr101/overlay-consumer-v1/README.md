# LR-101 · independently sealed opt-in overlays

This consumer stages **a source-only preview in an isolated Linux scratch directory**. It does not modify the frozen [catalog v2](https://github.com/Khayom1/orom-game/commit/87ceda1d0357d6167d7c74414710edcebabc0fbc), alter the [LR-097 materializer](https://github.com/Khayom1/orom-game/commit/b07e2056efbec859b2d14ca28d576ab3c528f9bf), merge a game tree, or activate a recipe. The owner cut is [b402a920](https://github.com/Khayom1/orom-game/blob/b402a920d00f62de5029602d6838eff4b93b6097/LIVE_REQUESTS.md). Use only known stationary private inputs and scratch outside every project and source folder.

## Independent controls

- Check planner program and lock exact SHA-256 before running them. Recheck the compiled v2 and both canonical materializer anchors, the owner and acceptance-history cuts, original companion files and selected role bytes. Selected file paths and Git blob IDs must match the accepted publication, independent of claims in the plan.
- Permit **whole atoms** only: clinic replacement, school LOD policy with the fixed route contract unchanged, both unrelated shop support additions as one complete pair, and the explicitly requested Du mat mesh + selector + overhead triple. The old and new near files can have the same size. Neither that nor an honest digest from the **wrong** version is evidence of compatibility.
- Require Du's explicit materializer selection; reject either archive with Du mat, reject mixed entry and stock archives, and do not stage a changed role with stale near, far, hinge, ramp or collision pairing. Keep authoritative role pointers and evidence pointers distinct. Archive bytes are kept under evidence, **never extracted**. They do not pick a new runtime asset.
- Defined holds are inherited, not removed: legacy siting, field school connection, native, mobile, packaging and release plus clinic approach connection, shop approach connections and source-view/native replay. No plan or successful seal makes activation possible.
- `preview` and `verify` make no file changes. `stage` writes the complete sealed directory privately, checks content, modes and exact paths, then publishes it with one Linux no-replace rename. `rollback` rederives the same exact receipt, verifies every byte, atomically retires that directory and deletes only its expected contents. The original scratch root and upstream bytes stay intact. A different selection, altered byte, wrong mode, link, unrelated directory or `project.godot`/Git ancestor is a refusal, not permission to delete or bypass the guard. Interrupted operations are not resumable into a dirty root or crash-recovery guarantees.

## Reproduce

Use Python 3.10+ on Linux. `PLANNER` is the frozen five-file LR-101 overlay planner; the execution inputs checked here are `overlay.py` and `overlay.lock.json`. `BUNDLE` is the exact 109-file planner fixture, including source dependencies and anchors. Those fixtures are not public files of this consumer. The selected payload is staged independently from the old materializer; old baseline data remains referenced rather than recopied.

```sh
work=$(mktemp -d /tmp/orom-lr101-overlay.XXXXXXXX)
src=(--planner "$PLANNER" --bundle "$BUNDLE" --scratch "$work")
opts=(--select clinic-porch-v2 --select school-lod-v1 --select shop-edges-v1)
python3 -IB consume_overlay.py preview  "${src[@]}" "${opts[@]}"
python3 -IB consume_overlay.py stage    "${src[@]}" "${opts[@]}"
python3 -IB consume_overlay.py verify   "${src[@]}" "${opts[@]}"
python3 -IB consume_overlay.py rollback "${src[@]}" "${opts[@]}"
rmdir "$work"
```

Run the independent peer replay in a new empty scratch directory:

```sh
set -o pipefail
work=$(mktemp -d /tmp/orom-lr101-check.XXXXXXXX)
python3 -IB test_overlay_consumer.py --planner "$PLANNER" --bundle "$BUNDLE" --scratch "$work" \
  | cmp - independent-overlay-result.json
rmdir "$work"
```

Use exit **0** for exact source projection, **1** for refusal and **2** when `--activation` is explicitly requested on a valid plan. The activation attempt performs no stage or rollback. `--compare-plan` accepts only the exact full independent planner output and rejects duplicate dictionary keys, not a partial recipe. Use the same explicit selections for all four operations. Default without selections emits only a seal with no overlay payload.

## Frozen evidence

| Projection exercised | Staged files including seal | Bytes |
|---|---:|---:|
| No overlay | 1 | 2,614 |
| Clinic, school, both shop support contracts | 9 | 77,932 |
| All four binding atoms with civic and materializer evidence | 17 | 328,594 |
| Corrected entry archive as evidence | 3 | 33,665 |
| Old stock archive as comparison evidence | 3 | 32,543 |

All five CLI lifecycles and a **default → combined opt-in → default** cycle reused an unchanged scratch identity where appropriate and reproduced receipts byte for byte. The **63** refusal controls include partial and duplicate plans, old-geometry/collision combinations, missing prerequisite bytes, crossed shop slots, archive mixing, invalid authority, same-length near substitution, hard links, nonprivate/live targets, lock contention and fault injection before install or retirement. An independent observer inspected both real no-replace boundaries. The complete input census of files, digests, modes and inodes remained unchanged. This is sealed source projection only, not a combined game candidate or physical handset evidence.
