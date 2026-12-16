# OROM LR-101 · exact opt-in source overlay planner

A **read-only plan**, not a catalog-v2 rewrite, deployment, materializer
rerun, gameplay fix or permission to do native work. The separately
published catalog v2 and materializer remain unchanged. Selecting
nothing leaves an empty overlay. Selecting an ID adds an unactivated
source proposal or an evidence reference; it does not apply a patch.

- [Owner LR-101 cut](https://github.com/Khayom1/orom-game/commit/b402a920d00f62de5029602d6838eff4b93b6097)
- [LR-097 receipt recording all six source-only handoffs](https://github.com/Khayom1/orom-game/commit/ab4adf8eda62fb51d43d907b801464003f9a930b)
- [Frozen catalog v2](https://github.com/Khayom1/orom-game/commit/87ceda1d0357d6167d7c74414710edcebabc0fbc)
  and compiled SHA-256 `88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45`

## Build the read-only fixture

Use Python 3.10+ and reviewed stationary regular files, not a live repository.
[overlay.lock.json](overlay.lock.json) defines the exact 109 inputs, 4,387,660
bytes. There is no network, search, archive extraction, output-file write,
or execution of source-pack code in the planner. It reads the two bounded
transport manifests in memory; the media stream is not decompressed.

1. Under `B/sources/<repo_path>`, supply every release file in the lock and
   every `dependency_files` item at its exact named path. Retrieve exact
   reviewed bytes from a trusted, prepopulated Git store by pinned blob
   ID (e.g. `git --no-replace-objects cat-file blob <git_blob>`). The map
   records commit, parent, tree, mode, SHA-256 and length. For `references/`
   the stored bytes are the historic player/config blobs, not game files.
2. Under `B/ledger/` supply `owner.md` and `receipt.md` as intact
   `LIVE_REQUESTS.md` blobs from the two exact cuts above, not markdown
   snippets or current branch files.
3. Under `B/anchors/` supply canonical `catalog-v2.json` from the trusted
   catalog-v2 `--print-catalog` replay and `materializer-default.json` /
   `materializer-du-mat-v3.json` from the exact LR-097 materializer
   `dry-run` output for each profile. The lock and published materializer
   replay fix the expected bytes for these three derived anchors.
4. Do not put logs, generated outputs, branch files or even empty extra
   directories inside `B`. Missing paths, symlinks, executable or altered
   files and unexpected paths are refused. Git objects outside the static
   fixture are not considered.

## Exact available choices

| Explicit ID | Source-level effect and non-negotiable guard |
| --- | --- |
| `clinic-porch-v2` ([04ad5381](https://github.com/Khayom1/orom-game/commit/04ad5381a6babcd1660f4a0ce921ead7d085ff93)) | Proposes replacing one complete clinic fixed set, 19→21, on the old exact pair. No old + new proximity boxes; keep original ramp/support meshes and defer the external connection. |
| `school-lod-v1` ([2cc0f463](https://github.com/Khayom1/orom-game/commit/2cc0f4639cb2e38fb409dfc33747c1585887bdb1)) | Adds the exact held view policy with stock shell pair and 23 already-reviewed fixed proxies. Loss of quiet/exclusion restores near or defers. No new geometry, colliders or forecourt support proof. |
| `shop-edges-v1` ([73964eca](https://github.com/Khayom1/orom-game/commit/73964ecaa1b61e0b455eb97cdecd1f9ba12c5100)) | One atom covers both shops. Only the exact floor cap and wedge are appended to each, once, using the held exact shell/leaf/hinge/canopy sets. Native terrain supports and door timing remain unverified. |
| `civic-visual-v1` ([9cf0e32e](https://github.com/Khayom1/orom-game/commit/9cf0e32eb8248aca0c8b9787cc40c34b514e4511)) | Fixed-camera CPU comparison of six immutable meshes. No binding changes and no hardware equivalence, visibility or gameplay claim. |
| `house-transport-entry-v2` / `house-transport-stock-v1` ([b5a09666](https://github.com/Khayom1/orom-game/commit/b5a09666331acedc5c156273c289c3320ab1b239)) | Distinct archive identities. V2 lists nine exact components; stock lists six obsolete stock-index GLBs and is archival comparison **only**. Either archive is offline transport evidence, never runtime or APK input. The IDs conflict. |
| `materializer-v1` ([b07e2056](https://github.com/Khayom1/orom-game/commit/b07e2056efbec859b2d14ca28d576ab3c528f9bf)) | Replay and independent verification evidence only. The old materializer is not assumed to install any clinic/school/shop role in this overlay. |
| `du-mat-v3` ([d67bc393](https://github.com/Khayom1/orom-game/commit/d67bc39369146c246ac293c4ca9152c96cf86fb7)) | A separate optional Du art atom: exact near, matching selector and 32 rebound overheads. Far/ramps/fixed/directions remain pinned. Explicitly requires `materializer-v1` and conflicts with both archives; neither archive contains this matched opt-in. Not the default and not native contact proof. |

The contract names its source-level roles separately from CPU/desktop
evidence, transport, materializer witnesses, and historical motion. Keep
the historic motion pairs separate; neither is a combined native candidate.
Evidence roles are not replacements. Within a binding, treat all roles
as an atom; do not accept a partial operation or add a known stale role.

## Replay and consume mechanically

```sh
python3 -IB overlay.py --bundle /path/to/B
python3 -IB overlay.py --bundle /path/to/B \
  --select clinic-porch-v2 --select school-lod-v1 --select shop-edges-v1 \
  --select civic-visual-v1 --select house-transport-entry-v2 --select materializer-v1
python3 -OB test_overlay.py --bundle /path/to/B
```

Repeat the same select flags and add `--compare /path/to/complete-plan.json`
to test an external proposal. Save command output **outside** `B`.
Selection order is canonical; duplicate, unknown, incompatible or unmet
dependent requests fail the whole proposal with exit 1 and no plan. Exit
0 means exact **read-only planning** only. `--integration` emits the same
plan but returns 2 for downstream holds. There is no activation switch.

The full result schema is `orom.j2.post-lr097-opt-in-plan/1`. It includes
all six `records` and separate optional records, even when unselected.
Use only `binding_operations` and `evidence_operations` for selections.
Within each atom, `roles` maps logical slot to exact `repo_path`,
`json_pointer`, `sha256`, `git_blob`, `bytes` and `commit`. For independently
authorized sandbox intake, path resolution is `B/sources/<repo_path>`.
`requires` identifies fixed baseline dependencies, not replacement files;
`requires_selection` and `conflicts` are explicit IDs. Binding atom
`evidence_roles` are evidence only. `anchor_receipts` lists immutable
input witnesses and the selected separate baseline profile. No executable
script is a selected role.

[replay.json](replay.json) records reproducible results. The 20-test suite
includes all 256 selection subsets: 112 exact source-only plans and 144
rejections. The default, all six, separate stock reference and Du optional
samples replay byte-identically; every valid plan keeps nine holds.
All native, terrain, view/collision, package-size, placement, device,
runtime and release claims remain held or unverified. Historical assets,
default selection and the prior game baseline are unchanged.
