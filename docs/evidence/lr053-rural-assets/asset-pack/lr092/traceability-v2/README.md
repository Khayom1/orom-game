# LR-093 / LR-094 · dated source-acceptance overlay

**Cut: 2026-12-16 08:10:19 UTC. Not an integrated candidate, build permission or release.**
This read-only overlay pairs the [owner inbox at eb37c47b](https://github.com/Khayom1/orom-game/blob/eb37c47bfd4ec608883bfa64c764aaedb0c827f0/LIVE_REQUESTS.md#L754-L768)
with the [immutable LR-001…092 baseline](https://github.com/Khayom1/orom-game/tree/dca4d46fd1d3e062e49e8cf9e71d21d0d14037eb/docs/evidence/lr053-rural-assets/asset-pack/lr092/traceability-v1).
It does not change the ledger, evaluate anyone's current availability or treat Markdown status as proof of gameplay.

## What changes

- LR-093 and LR-094 remain **partial**. The same six J2 assignments were recorded at [intake and reaffirmation](https://github.com/Khayom1/orom-game/blob/eb37c47bfd4ec608883bfa64c764aaedb0c827f0/LIVE_REQUESTS.md#L1175-L1178).
  For this cycle, one coordinator plus six workers, zero reserve. This temporarily replaces LR-091 and only the related reserve clause of LR-092. No second team, seventh worker, permanent reviewer or billing inference. Independent review rotates; failed criteria reopen.
- LR-087 and LR-092 stay partial. Four new reviewed **source** changes address three baseline asset holds and the separate grocery-canopy gap. The general shop depends on its own v2 hinge; the grocery canopy depends on the exact grocery v2 matched set, never a stock/v2 mix. The visitor's blocked far entrance must not appear during visibility, occupancy, approach or uncertainty: force near or defer. See `delta.json` for accepted scopes, raw Git pins and exact receipt lines.
- The previous 27 complete rows still mean 17 historical records and 10 offline asset packages. Do not add four to that total or turn it into a percentage of the game. Effective classes: 27 complete, 24 partial, 25 standing, 12 superseded, 2 blocked, 4 unverified.
- All old catalog, combined-source, native, approval and post-approval device holds remain. Added holds cover the distinct house projections, inward vector, porch, school sweep, cross-package regression and single-source motion replay. Houses stay preserved, not cleared for new placement or step-free claims. These are **cut-specific** holds, not a finding about later commits.
- The visitor [player source](https://github.com/Khayom1/orom-game/blob/2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b/game/player.gd) and [canopy player source](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/game/player.gd) share capsule dimensions and launch/gravity constants but differ in transform-write behavior and Git blob. This is not a diagnosis of an engine defect. Local modeled contacts cannot be combined into a native pass. A single exact runtime source with ordinary controls, rollback, visibility and collision evidence is still required. J1 is the sole integration owner.
- The 30 FPS/33.3 ms target and optional measured 60 are not results. Keep matched cold, fog, village, driving, simulation and streaming workloads; compare against the prior signed baseline, separating desktop proxies from physical A35 tests. Do not infer device results, approval, CI, build, export, signing, upload, spend, PR or protected merge authority.

## Offline reproduction

Python 3.9+ standard library. Start in this directory in a trusted checkout, with the parent at `../traceability-v1` and the referenced exact Git objects already local (including historical side branches and the inbox). Nothing below fetches, checks out, builds or executes witness source. Verify the outer checkout separately: hashes protect data against drift, not simultaneous replacement of the verifier and data. Missing objects are a blocker, not permission to use branch tips.

```sh
set -eu
tmp=$(mktemp -d)
export GIT_NO_LAZY_FETCH=1
python3 -I -B - "$tmp" <<'PY'
import json, pathlib, subprocess, sys
d = json.loads(pathlib.Path("delta.json").read_bytes())
out = pathlib.Path(sys.argv[1])
def git(*args):
    return subprocess.check_output(["git", *args])
def expect(ok):
    if not ok: raise SystemExit("wrong Git pin or lineage")
for name, w in [("ledger", d["ledger"]), *d["witnesses"].items()]:
    obj = w["commit"] + ":" + w["path"]
    expect(git("rev-parse", obj).decode().strip() == w["blob"])
    if "tree" in w:
        expect(git("rev-parse", w["commit"]+"^{tree}").decode().strip() == w["tree"])
        expect(git("rev-list","--parents","-n","1",w["commit"]).decode().split()[1:] == [w["parent"]])
    (out/name).write_bytes(git("cat-file","blob",obj))
for row in d["rows"]:
    owner = row["owner_change"]
    expect(git("rev-parse",owner["commit"]+":LIVE_REQUESTS.md").decode().strip() == owner["blob"])
for name in ("reconciliation.json","receipt.json"):
    p = d["parent"]
    expect(git("cat-file","blob",p["commit"]+":"+p["path"]+"/"+name) ==
           (pathlib.Path("../traceability-v1")/name).read_bytes())
PY
python3 -I -B check_delta.py --ledger "$tmp/ledger" --witness-dir "$tmp" > "$tmp/result"
cmp "$tmp/result" receipt.json
python3 -I -B test_delta.py --ledger "$tmp/ledger" --witness-dir "$tmp"
```

`--base DIR` permits a different baseline location. Instead of a raw directory, `--witness-json FILE` accepts exactly the 12 witness keys mapped to the original UTF-8 file text, not parsed/reserialized JSON. `--show-rows` prints all 94 effective labels. Parent evidence lines refer to the original ledger, not this newer one: lines 754 and later in the historical suffix move by +16. The verifier recovers and byte-checks the entire original ledger by removing exactly two declarations and the appended history. It checks the frozen parent matrix and receipt, but does **not** replay its 26 source witnesses; use that sibling's own instructions for the independent baseline replay. This verifier audits the new reviewed inputs and their cross-contract consistency; it does not rerun the individual packages' mesh or physics proofs.

Exit **0** = valid snapshot only; **1** = invalid data; **2** = `--require-ready` refused for this dated source-only overlay; **3** = a separately supplied `--current-ledger FILE` differs, even by one byte. Freshness is not inferred when that argument is absent. A newer cut needs a new reconciliation, never an edit to the historical receipt.
