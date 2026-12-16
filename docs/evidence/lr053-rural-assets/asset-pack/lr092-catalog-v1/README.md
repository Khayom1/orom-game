# OROM • LR-092 source intake, revision 1 (HOLD)

This is an offline asset contract for J1, **not** a merge, playable candidate,
placement approval or permission to produce an APK. The three house variants
remain on hold. An omitted or stale source is a hard error, not evidence of
a smaller successful integration.

## Reproduce in a private, isolated workspace

Use the trusted, reviewed copies of all five files in this folder, Python
3.10+ and an already populated local Git store. The checker never fetches
refs, checks out a game, writes files, executes imported kit scripts or
runs a workflow. Tests create and retire a temporary flat copy. Do not
point the checker at untrusted repositories, active trees or event payloads.

    python3 -IB check_catalog.py --git /path/to/local/repository
    python3 -IB check_catalog.py --git /path/to/local/repository --intake
    python3 -B test_catalog.py --git /path/to/local/repository

Instead of `--git PATH`, use `--bundle DIRECTORY` for a stationary, non-executable,
regular-file-only union of the exact paths in [sources.lock.json](sources.lock.json)
and its pinned LR-084 assets.lock.json. Keep the three historical motion
references in separate `references/<commit>/<original path>` slots as listed in
the new lock. They are witnesses, **not** patches or suggested runtime files.
Missing and extra files, symbolic links, altered bytes or permissions fail.
The Git mode reads only the locked blobs locally; it does not treat unrelated
objects in the store as candidate inputs or authenticate a repository.

An ordinary run returns 0 for exact **source identity**; it will still print
the holds. With `--intake`, exit 2 is an explicit source hold (expected here).
Exit 1 indicates an input, comparison or verification failure. No result of
this checker grants placement or APK approval. Supply `--print-catalog` to
replay the entire verified catalog. Supply `--compare proposed.json` to check
a complete proposed equivalent against the computed plan. Partial plans,
wrong LOD/leaf or variant substitution, extra promotional fields and invented
approvals fail. This checks an asset contract, not a J1 runtime implementation.

## Source lineage and selection

The exact commit, parent, tree, path, regular file mode, Git blob, byte length
and SHA-256 are in the lock. The previous 358-file foundation is incorporated
by reference to its immutable, reverified LR-084 lock. All 453 input files
(20,683,719 bytes) were rehashed: 358 prior assets/evidence, six LR-084 gate
files, 51 original LR-087 files, seven general hinge files, 28 reviewed
correction files and three historical motion inputs. The full
[catalog](catalog.json) separates each mesh, origin, LOD, proxy, contract,
source restrictions and reference-only predecessor. The lock SHA-256 is
`528ce0c776fd5c7254eda1e65042856f6e2b911809f7abfc381cccd37d299b50`.

| Package | Exact selection and limits |
| --- | --- |
| LR-084 | 11 pinned package deltas at cd2c3f71's lock; do not stack material, seasonal or far alternates. Existing low-apricot placement hold remains. |
| Houses | ec2a1e2b, all three compounds retained for comparison, **not eligible**. Reconcile porch overhead, low plinth and inward-vector corrections before a new source review. The yard is 70 mm below the indoor floor. |
| General shop | Original 284c82db shell, b60e3b56 leaf + contract (six moving boxes), c0a2f7cd shared convex overhead in addition to 20 fixed boxes. Never mix a stock leaf or pivot. |
| Grocery | Replace both shell tiers, leaf and pivot together with f21a40f2; use 393eb88c's additive overhead once for both tiers, 19 fixed plus six moving boxes. Never select a stock shell. |
| Visitor office | 2a20de7f shells, 6795574d replacement contract (18 boxes total, not 15+18); use near for occupancy, visibility, approach or uncertainty and defer when near is unavailable. |
| Clinic | 8e6b7fef; share the walkable planes, ramp wedge and solid boxes. Static doorway evidence only. |
| School | fa4ccb34; the 1.58 m square and 1.56 m strip are static, not a swept turn or route. |

Eight building shell pairs total 20,654 near and 5,688 far triangles excluding
the two separate 72-triangle leaves. This is an archive sum, not concurrent
render cost, GPU memory, frame rate or a count of placements. Three compounds
are not extra household registrations. No new external asset licence is
asserted. The prior gate and per-kit README files are source evidence, not
commands to run or files to ship with the game.

## Integration boundary

The office and shop movement proofs were based on different historical
player blob IDs; replay all candidate thresholds, capsule jumps, walk and
camera paths against **one** reviewed game SHA and candidate tick settings.
Use persistent collision across visual LOD switches. Stage no partial
kit, never apply the office colliders twice, and do not suppress movement
to pass a gate. J1 retains placement, physics/navigation, save/reload,
full-route performance and device checks. Review corrections by publishing
a separate, re-pinned source catalog; there is no runtime or command-line
bypass. Roll back by deferring the affected slice and retaining the
previously approved game baseline, not by enabling held stock geometry.
Neither release approval nor candidate-native acceptance is represented here.

The 29 tests cover exact replay, CLI failure/hold handling, wrong historical
motion inputs, missing catalog entries, stale mesh and proxy pairs, missing
or duplicate overheads, fabricated permissions, unsafe paths and altered
legacy data. Both Git-object and flat-union replay return identical catalogs.
