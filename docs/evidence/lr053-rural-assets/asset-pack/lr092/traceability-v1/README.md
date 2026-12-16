# LR-092 · source and acceptance reconciliation

**Not a release receipt.** This frozen J2 assessment covers all 92 declarations in [the owner request at 07:57:34 UTC, 16 Dec 2026](https://github.com/Khayom1/orom-game/blob/66254af2ff18edba3b141b2e550b456fe7c66871/LIVE_REQUESTS.md#L746-L752). It does not rewrite the ledger, merge the inbox, supervise J1 or approve integration, a build, signing or upload. Later evidence is a new cut, not permission to reinterpret these bytes. Check current tasks separately before any action.

## How to read the snapshot

- `reconciliation.json` has one row for every LR with original heading, declaration range and status, scope, classification, evidence level, dated-history lines, selected source witnesses, supersession links where applicable and an assessment. Lines count from 1 in the exact linked commit. Repeated history headings do not create new tasks. Scope describes review boundaries, not assignment authority.
- **27 complete = 17 historical administrative responses or setups + 10 independently reviewed offline asset/evidence packages**, not 27 gameplay features. The rest: 22 partial, 26 standing, 11 superseded, 2 blocked and 4 unverified for current combined acceptance. No percentage of game completion follows from these categories. Some old fields still say NEW although subsequent dated receipts exist. Supersession only replaces the obsolete part; access, cost and quality protections persist.
- Evidence level is the strongest relevant *scoped* receipt cited, not a claim the checker performed an engine test. `native` means a historical isolated native report, `device_report` the owner's old build16 observation without measured A35 telemetry, `asset` offline acceptance, `record` a dated receipt, `source` static evidence, `policy` a standing or superseded rule. LR-003/004/006 retain their earlier results but lack a new combined replay. LR-068 lacks combined property and daily-life acceptance. Historical J1 evidence is read-only.
- The source index binds 26 individually fetched files to commit, tree, path, Git blob, SHA-256, bytes and ledger line. Each sampled file was matched to the commit diff and independently read by full SHA from GitHub. This samples real scripts, manifests and proofs; it is not a complete asset catalog or a guarantee about every file in those trees. `receipt.json` captures a full 201,253-byte witness replay. The tool reads source as data, not code.
- The locked ledger and matrix checksums detect drift from this reviewed snapshot, not author identity or the integrity of a replaced verifier. Trust the pinned delivery commit, not an arbitrary copy.

## What still blocks acceptance at this cut

| Gate | Evidence still required |
| --- | --- |
| J2 assets | Correct and review the stock grocery's 9 mm margin, visitor-office ceiling and occupied/visible near LOD, and separate general-shop canopy. Keep the accepted v2 leaf and pivot paired. Supply a verified combined catalog. |
| Placement | Do not take the 70 mm house transition as step-free. Keep the original low apricot off the arbitrary-yaw 4 m placement; the measured bound on studied grades requires at least 4.025 m plus tolerance. Optional surface swaps increase modeled mip load. |
| J1-only combined acceptance | One pinned consolidated candidate, manifest, rollback and prior signed reference, ordinary control/camera/building routes, linked homes/people/livestock, fleet behavior and cold load, save and LAN, matching rendering/audio and frame/memory/thermal proxies. The isolated #38, #41 and #42 scopes are not the same candidate. |
| Authorization and device testing | LR-085 still requires a fresh specific owner decision **after** source readiness. Actual phone performance is a separate post-approval gate, not a prerequisite for requesting a first device test. No automated release path. |

## Offline replay

Python 3.10+ standard library only. Keep this directory read-only. Supply the exact **original bytes** of the historical ledger, not a current working copy. From a local repository containing the immutable objects, use a new external temporary evidence directory. These commands require no checkout, merge, CI, Godot or APK. Do not use a partial clone that may lazily fetch missing objects.

```sh
# Run in this package directory, inside a complete local Git working tree.
work="$(mktemp -d)"
export GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1
git cat-file blob 66254af2ff18edba3b141b2e550b456fe7c66871:LIVE_REQUESTS.md > "$work/ledger.md"
python3 -I -B check_trace.py --ledger "$work/ledger.md"
python3 -I -B - "$work" <<'PY'
import json, pathlib, re, subprocess, sys
folder = pathlib.Path(sys.argv[1])
for key, item in json.loads(pathlib.Path("reconciliation.json").read_bytes())["witnesses"].items():
    if not re.fullmatch("[a-z_]+", key) or not re.fullmatch("[0-9a-f]{40}", item["commit"]):
        raise ValueError(key)
    raw = subprocess.check_output(["git", "cat-file", "blob", item["commit"] + ":" + item["path"]])
    with (folder / key).open("xb") as stream:
        stream.write(raw)
PY
python3 -I -B check_trace.py --ledger "$work/ledger.md" --witness-dir "$work" > "$work/replay.json"
cmp "$work/replay.json" receipt.json
python3 -I -B test_trace.py --ledger "$work/ledger.md" --witness-dir "$work"
```

Alternatively, use `--witness-json` with an object mapping all 26 keys to the exact UTF-8 file strings. Without either witness option the output explicitly says ledger-only, zero sources replayed. No original ledger or duplicate repository source is shipped. The optional `--current-ledger FILE` reports exit 3 on any changed bytes, including later append-only records: inspect the new evidence instead of silently promoting this old snapshot.

Exit 0 = snapshot integrity only; exit 1 = invalid data; exit 2 with `--require-ready` = **not ready**, as required here. The verifier cannot produce a positive release claim. A future candidate needs independent new evidence and a new reviewed assessment, not edited historical rows.
