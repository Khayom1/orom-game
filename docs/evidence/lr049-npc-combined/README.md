# LR-049 · NPC combined source checkpoint

**Draft, not playtested as a combined tree and not promotable.** First parent is the pinned [Highland review #41](https://github.com/Khayom1/orom-game/pull/41) `1b0cf1f72ecc85d584c7ae139f794431363768fb`. This is not a change to main or a release. Source proof here supplements rather than replaces original worker and eventual combined native evidence.

| Review lane | Pinned origin | What it contributes to this checkpoint |
| --- | --- | --- |
| Housing | #27, #28, #40 | Corrected playable courtyards, 40-household source roster and two physically built Bogiston homes. #40 supersedes four historical #28 paths. |
| Pilot | #39, #42; stacked on Housing | Exact #39 appearance retained once, p021/p022 offline-only native actor pilot (up to four bodies, two per home), no implicit activation of unplaced rows. |
| Routine | #34 | Said and Zebo completed porch routine and rain fallback. |
| Doorway | #37 | Main start and doorway physics recovery of already existing residents. |
| Gait | #43 | Dry civilian stride phase from realized movement. |

The source ledger pins the original SHA, original base, selected file origins and blobs, local review layers and generator inputs. The final source assembly retains every untouched #41 file and does not include #38 fleet, #44 seat scan, #45 audio, external asset lanes, deployment, Android signing or workflow changes.

## RuralWorld collision

The `RuralWorld` file is assembled from exact review hooks, not replaced by a file from an older branch. #41's import, old-cell decor sample, 14 m Highland-shelter clearance, and Highland landmark dispatch remain unchanged. #40 adds the two Bogiston structures at site load and covers their roof detection; #42 adds the offline population pilot at the end of world setup. The three exact upstream patch sequences reproduced their original whole files before composition. Removing both narrower NPC patches from the composed text gives byte-identical #41. Removing the pilot and Highland patches gives byte-identical #40. Independent patch order yielded the same intermediate file. These are source checks, not terrain or NPC runtime evidence.

The pinned `tools/rural_assets.py` generation function was independently run with immutable Git-blob-verified source bytes. It first reproduced the exact #41 manifest; the regenerated manifest is different only for `game/rural_world.gd` and `game/settlement.gd`. This is **not** a Godot mesh bake. The existing `assets/rural/baked/` output and manifests are ignored generated export files. Do not run against stale inherited bakes or use this draft to sign a build.

## Next exact-head verification

1. Fetch the full checkpoint and its pinned ancestry and run the reviewed `tools/orom_integration_preflight.py` from outside a clean candidate worktree. `source-ledger.json` is evidence of review scope, not a passing receipt. Populate `base`, `candidate`, `coordination`, `generated`, and `fixtures` in the standard schema, and use its `review_workers` as `workers` in listed order. Add an `evidence` worker for the **last extra parent** of this review checkpoint: `base` = first checkpoint parent, `head` = last extra parent, `paths` = this README and its sibling source ledger, `dependencies: []`. The initial plan leaves receipts empty. Do not bypass clean-check, scope, overlap, independent receipt, or physical device guards.
2. Verify the exact engine and imported resources in a disposable offline workspace. Run `python tools/rural_assets.py --check`, then `godot --headless --path . --script res://tools/bake_settlements.gd` with fresh output. Require `OROM_SETTLEMENT_BAKE_OK 48`, valid mesh file hashes and the exact settlement, model and layout source hashes. Compare unchanged bakes where appropriate, and load the corrected bakes in ordinary Main.
3. On the combined checkout run project lifecycle, highland/layout/walk and checkpoint regressions, prior rural house and ordinary resident tests, followed by the whole #27/#34/#37/#39/#40/#42/#43 overlay fixtures and the two Python registry suites. Preserve any failed measurements.
4. Full promotion still requires the independent LR-047 receipts including signed source16 expansion, world traversal/material stability, fauna, vehicles, graphics/audio, real LAN/save and a physical Galaxy A35. Do not transfer old PR results to this SHA.

The roster has 40 authored households / 159 identity rows, not 159 physical residents. This rollout links 11 homes (47 rows) including both newly verified-in-isolation homes; 29 homes remain unplaced (112 identities), production LAN and persistence beyond process are not demonstrated by the pilot. Role and budget claims must be checked in ordinary play. No APK, engine run or bake on the combined checkpoint is represented here.
