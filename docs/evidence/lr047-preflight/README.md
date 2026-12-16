# LR-047 · Same-source pre-promotion gate

Run `tools/orom_integration_preflight.py` **from a reviewed copy of the gate outside the candidate**, against the exact candidate checkout. It compares Git tree object identities and checks local worktrees without editing, fetching, using the network, running fixture code, creating branches, or performing promotion. Python 3.11+ and Git are required. Keep the reviewer-authored plan and receipts privately outside the worktree, or under its ignored `build/`.

## Reviewer procedure

1. Record an exact immutable integration-base commit and per-worker owned file paths, dependency, deliverable, and test/resource budget in the private ledger before work starts. Assign shared paths deliberately and have the reviewer choose explicit overlap outcomes. The machine schema below records source-scope and acceptance fields; the scheduling and owner authorization ledger is separate.
2. Fetch exact reviewed worker commit objects into the local Git database before running offline. Prepare one candidate checkpoint whose first parent is the exact base, with no other parents except optional exact reviewed worker heads. Keep the old signed APK and each original branch untouched. Review real code, changed assets/licensing and all shared-path outcomes. A changed scope or candidate SHA needs fresh review and new receipts.
3. Before consuming engine time, run a tree rehearsal against the clean combined worktree. `TREE_ONLY_NOT_PROMOTABLE` is not a release or approval. Keep source/manifests under review; regenerate changed provenance offline using the known checked-out generators and confirm each tool's `--check` result. Do not replace a required test with metadata.
4. Run the actual fixtures on the **combined** commit and record independent result IDs and hashes of original raw evidence. Pass this gate before promotion, then use the existing owner-approved release workflow. A refusal means repair/reassemble, or omit the regressive worker delta and choose a new review plan; preserve good worker commits and the signed reference. Do not weaken a protection or repeat a released build blindly.

```sh
python3 -B tools/orom_integration_preflight.py --list-fixtures
python3 -B tools/orom_integration_preflight.py "$PLAN" --repo "$CANDIDATE_WORKTREE" --tree-only
python3 -B tools/orom_integration_preflight.py "$PLAN" --repo "$CANDIDATE_WORKTREE" --evidence-dir "$PRIVATE_EVIDENCE"
python3 -B -m unittest discover -s tests -p test_orom_integration_preflight.py -v
```

Linked worker worktrees still at a pinned head are checked automatically. If a
reviewed worker has a checkout in a separate clone, pass it explicitly, for
example `--worker-checkout "terrain=$TERRAIN_CHECKOUT"`. The output names checked
worker worktrees; other workers are checked as immutable commit objects, not as
running workspaces. An omitted separate checkout is not proof of cleanliness.

## Plan schema

This is a tree-only example based on the real review parent and PR #20.
Replace the `candidate` placeholder with a full local checkpoint SHA. This
one-worker example requires a different candidate than the two-worker rehearsal
described below.

```json
{
  "schema": 1,
  "base": "6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21",
  "candidate": "<full checkpoint SHA>",
  "workers": {
    "terrain": {
      "base": "6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21",
      "head": "10f6bbcbea465be4383da8cf70651940a00d3f6c",
      "paths": [
        "assets/rural/manifest.json",
        "game/rural_layout.gd",
        "qa/ridge_bank_grade_test.gd",
        "qa/ridge_bank_walk_test.gd"
      ],
      "dependencies": []
    }
  },
  "coordination": {},
  "generated": {},
  "fixtures": {}
}
```

- Use **exact filenames**, not globs. Use full lowercase 40-digit Git commit
  IDs, not branch names or abbreviations. Every commit in a worker's linear
  review chain must respect the scope, even a change reverted later.
  An independent worker has the plan's base and no dependencies. A stacked
  worker lists one earlier worker by ID and uses that worker's reviewed head as
  its base; order workers topologically. Shared files in declared scopes need
  coordination even when only one worker eventually changed them.
- `coordination` maps each shared path to
  `{"workers":["save","terrain"],"from_worker":"terrain","approval_id":"review-84"}`.
  The sorted list must identify the scoped owners; the chosen reviewed tree must
  have changed the file. Hand edits to resolve conflicts are **not** automatically
  accepted: place and review the reconciliation on a scoped worker head first.
  This ensures provenance, but the reviewer must still judge semantics.
- `generated` maps each exception path to
  `{"generator":"tools/rural_assets.py","generator_blob":"<Git blob ID>","inputs":{"game/rural_layout.gd":"<Git blob ID>"},"sha256":"<combined file SHA-256>","approval_id":"review-85"}`.
  Only known provenance manifests in the tool's allowlist are eligible. Record
  input and generator IDs from the combined tree along with privately approved
  regeneration evidence; the tool checks the recorded IDs and output bytes,
  not whether an arbitrary generator produced them. Use
  `git rev-parse "$CANDIDATE:tools/rural_assets.py"` for a Git blob ID and
  `sha256sum` on exact output bytes for a file hash.
- The policy refuses worker deletions/renames, type/mode changes, out-of-scope
  additions, unreviewed combined modifications and protected signing, workflow
  or coordination files. Protected or intentionally destructive changes need a
  separately reviewed workflow. No broad manifest override is available.
- `fixtures` maps **each** required ID below to `{"path":"results/<id>.json","sha256":"<receipt SHA-256>"}`.
  Paths inside `--evidence-dir` must be ordinary relative paths, not traversal
  outside it. Use one receipt and distinct original raw evidence per fixture.

### Combined acceptance receipts

| Fixture ID | Expected reviewer-verified evidence |
|---|---|
| `lr042-signed-reference` | Output from [PR #21](https://github.com/Khayom1/orom-game/pull/21)'s `tools/check_lr042_reference.py` with `--require-expansion`, exact combined commit, private original source16 ZIP and pinned apksig; envelope and connected-route result are not measured playability. |
| `world-traversal-streaming` | Equivalent playable routes across old/new districts, walls and stream boundaries, loaded/collision observations, measured expansion. |
| `terrain-physics` | Native floor and traversal acceptance, ridge and shelter, contacts and route continuity. |
| `fauna-gameplay` | Ordinary-play signed-reference comparison where available, real encounters, streaming and bounds, no hidden replacements. |
| `vehicle-gameplay` | Working normal-play discovery, baseline vehicle compatibility, controls and collision along representative rough roads. |
| `graphics-audio` | Matched visual/audio evidence and unchanged or improved material, rendering, mix and relevant settings. |
| `save-lan-offline` | Existing save recovery, independent local slots, LAN compatibility and offline behavior. |
| `galaxy-a35-performance` | Exact candidate on a physical Galaxy A35, equivalent scenes/settings, provenance and frame pacing against LR-034. No emulator or desktop substitution. |

A receipt has exactly these fields (shown with placeholders):

```json
{
  "fixture": "terrain-physics",
  "candidate": "<full combined commit SHA>",
  "result_id": "local-native-20261216:terrain-physics",
  "passed": true,
  "raw": "raw/terrain-physics.log",
  "raw_sha256": "<raw evidence SHA-256>",
  "kind": "native-runtime"
}
```

Kinds: `signed-reference-check` for the signed reference comparison;
`physical-galaxy-a35` required for the handset performance fixture;
`native-runtime` or `physical-galaxy-a35` for other runtime fixtures.
The LR-042 receipt's raw JSON is additionally checked against pinned source16,
exact candidate and the two strict expansion flags. For other evidence, a hash
binds receipt bytes and raw evidence to the plan, and the tool enforces candidate,
fixture, PASS and result ID. It cannot know whether a reviewer entered what really
happened; a reviewer must inspect logs, screenshots, recorded metrics and device
details. Do not substitute synthetic proof for physical acceptance. The gate
never verifies a new signing key or uploads any APK/ZIP.

## Local evidence (2026-12-16 UTC)

- Git 2.56.1 / Python 3.12.16, 17 synthetic tests passed with real disposable
  repositories: incorrect histories and dirty checkouts, silent revert,
  overlap, protected paths, authorization-free generated substitution, wrong
  or altered receipts, non-expansion and emulator evidence were refused.
- The immutable [PR #20](https://github.com/Khayom1/orom-game/pull/20) head
  `10f6bbcbea465be4383da8cf70651940a00d3f6c` and
  [PR #21](https://github.com/Khayom1/orom-game/pull/21) head
  `1af31a727600603e1284efaac9128fed8d22b1a1` were read as exact Git objects.
  Both shared the `6fab2c4` review base. Eight exact disjoint paths assembled
  locally at `5871677103c2ec55f72f6afc46efb3c987573083`, tree
  `570a423dde5c0e0be977ffa85bb9c8040d95d94d`. Tree-only rehearsal passed;
  promotion refused because no combined receipts existed. The commit is a
  disposable local test object, not a published integration or release.
- Counterexample `f03b1443fa88f371e25dd6dfd69129b3742d8d33` used the same
  base and worker pins but left out `game/rural_layout.gd` from PR #20.
  The tool exited 1 and identified that exact omitted file.

### Enforcement and limits

This is the local promotion stop for a reviewer who runs it, not a
GitHub branch-protection check, APK verification, automated secret scan or
assertion that ignored files are pristine. It does not edit workflows or
automatically schedule tests. Git object IDs pin immutable content; exact path
and mode comparisons are independent of text diff rendering. Fixture receipts
cannot decide world quality, verify raw device identity or replace approval.
No merge, protected-branch edit, signing, artifact release, external runtime or
additional spending was exercised for this gate.

Technical basis (Git Project documentation, checked 2026-12-16):
[git-ls-tree](https://git-scm.com/docs/git-ls-tree) for recursive NUL-delimited
tree object entries, [git-status](https://git-scm.com/docs/git-status) for stable
porcelain dirt detection, [git-worktree](https://git-scm.com/docs/git-worktree)
for linked checkout metadata. No third-party source or game asset added.
