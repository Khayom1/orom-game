# LR-097 · exact J2 source materialization and rollback

This is an offline **consumer** of the already published
[LR-092 catalog v2](https://github.com/Khayom1/orom-game/commit/87ceda1d0357d6167d7c74414710edcebabc0fbc),
not a rewrite, merge, release candidate, placement or game import.
The six upstream acceptance holds remain: legacy siting, school forecourt,
native integration, mobile/device tests, packaging and release. J1 owns
the exact runtime candidate and separate owner approval.

## Obtain the exact input sets

Use the published seven files of `lr092-catalog-v2` and its eight-file
[LR-092 catalog v1](https://github.com/Khayom1/orom-game/commit/bb500a5ffd037e75d6883c19f6e38558999f7bb0)
subtree, not editable working copies. A trusted local Git store may already
have the frozen blobs; otherwise use the exact 497-file v2 source union,
including the three historical witnesses. Those witnesses and asset
generators are **not** copied. The optional nine files at
[`d67bc393`](https://github.com/Khayom1/orom-game/commit/d67bc39369146c246ac293c4ca9152c96cf86fb7)
must remain a separate flat directory, or already be in the local Git store
when requested. No network, fetch, Git checkout, Godot import or workflow
runs here. Unrelated local Git objects are not inputs.

[upstream.lock.json](upstream.lock.json) pins both publication trees and
each file's path, mode, Git blob, length and SHA-256. All seven v2 release
files are checked before its pinned verifier runs; it replays the exact
v1+v2 catalog and assets. A matching upstream branch name alone is insufficient.
Use reviewed, stationary private inputs. These tools are not a sandbox
for arbitrary input scripts or hostile concurrent modification.

## Read-only preview, materialize, verify, rollback

Python 3.10+ (standard library). Use a new, owned mode-0700 directory on
Linux outside any Git repository, Godot project and the input trees.
This directory must already be empty. On a filesystem that cannot do an
atomic no-replace rename, staging refuses; it never copies into a live target.
Receipts contain relative paths and canonical JSON, not machine paths,
timestamps or hidden environment state.

```sh
work=$(mktemp -d /tmp/orom-asset-preview.XXXXXXXX)
src=(--catalog /absolute/path/to/lr092-catalog-v2
     --base /absolute/path/to/lr092-catalog-v1
     --git /absolute/path/to/trusted-prepopulated-git-store)
python3 -IB materialize.py dry-run  --scratch "$work" "${src[@]}"
python3 -IB materialize.py stage    --scratch "$work" "${src[@]}"
python3 -IB materialize.py verify   --scratch "$work" "${src[@]}"
python3 -IB materialize.py rollback --scratch "$work" "${src[@]}"
rmdir "$work"
```

Replace the `--git` pair with `--bundle /path/to/exact-input-union`
for offline flat input. If redirecting stdout, keep your output file
**outside** the empty scratch or source tree. `dry-run` creates nothing.
`stage` builds privately, checks every file and publishes the entire
`source-handoff/` directory atomically. `verify` compares exactly to a
freshly derived plan, including modes, folders, content and the receipt.
`rollback` removes that verified tool-created snapshot only, returning
the **same** directory to its original empty contents. If unexpected files,
links, modifications or a different selection are present, verification and
rollback refuse. An interrupted operation can leave an incomplete scratch
directory; do not resume into it or accept it as a candidate.

The optional layout must be explicit for **every** action:
add `--opt-in-du-mat --mat-source /absolute/path/to/houses-entry-mat-v3`
to the commands above. With all nine optional blobs already in `--git`,
`--mat-source` is unnecessary. There is no in-place patch, implicit switch,
saved flag or automatic fallback. To return to v2 after testing the optional
layout, finish optional `rollback`, then `stage` again without either mat flag.
Do not copy the snapshot over a world or call it a runtime rollback.

## What the receipt enforces

- Eight exact building recipes. A role is a specific relative file and,
  for combined contracts, a specific JSON pointer. Treat these roles as
  one compound-local set, not instructions to enumerate sibling files
  or instantiate both LODs. Nothing is added to a live game.
- The shops bind their exact shell/hinge/leaf/canopy combinations. The
  office and school use their reviewed **replacement** proxy sets once.
  The clinic keeps the original authoring contract.
- Each house uses its matched corrected near, **original unindexed far**,
  one persistent ramp mesh and exact ramp hulls/directions, original
  fixed proxies and rebound overheads once. Never use stock near,
  stock-indexed far or stock selector. No far-only interaction.
- The opt-in only changes Du's near, selector and overhead binding;
  that selector's 32 overheads bind the new digest while the exact far,
  two hulls, ramp and original proxies are retained. All 108 changed
  ordered corners and unchanged overhead packets are checked. The
  default modeled mat/foot contacts are visual, not native blockage.
  The optional art is not a site, engine, performance or playability pass.
- The conservative LR-084 source profile retains 69 original near/far
  pairs, eight base material triplets and exact provenance and siting
  evidence. All 358 legacy inputs are still reverified. The receipt names
  59 deferred asset paths, including comparison pairs, unchosen seasonal
  phases, long-repeat triplets, alternate far art, low apricot and bank
  willow. These assets are not overwritten or lost, but this projection
  never imports their alternatives together or decides their placement.
- An output solely contains selected data plus the canonical receipt.
  No scripts, source project, branch overlay, assets outside the pin,
  native scenes or historical motion files enter the selected tree.
  Neither profile is an engine-ready scene.

## Reproduction evidence

[replay.json](replay.json) records `dry-run → stage → verify → rollback`
for default, opt-in and default again using both flat and Git modes.
Default receipts and every staged file replay byte for byte across the
variant round-trip. Payload totals exclude the receipt itself.

| Source projection | Files | Bytes |
| --- | ---: | ---: |
| Exact v2 default | 225 | 8,575,134 |
| Explicit Du mat | 227 | 8,594,594 |

Rerun the tests with these exact snapshots:
```sh
python3 -B test_materialize.py --catalog /path/to/v2 --base /path/to/v1 \
  --bundle /path/to/v2-exact-inputs --mat-source /path/to/mat-subtree \
  --mat-git /path/to/local-store-with-the-optional-blobs
```
Switch to `--git` for primary Git-mode replay. `--mat-git` independently
tests optional selection without a separate mat folder; omit it if those
objects are not preloaded. The proved runs were 29 passes in flat mode
and 28 in optimized Python/Git mode (one flat-only case marked skipped).
Controls include worktree targets, wrong digests, stale same-size Du near,
wrong shared overhead, missing ramp, extra files and empty folders,
executable/link substitutions, fake receipt approval, no overwrite on an
existing destination and cleanup after a write failure. Success is evidence
of exact materialization and reversibility only.
