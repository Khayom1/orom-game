# J2 · LR-084 source gate and LR-085 release hold

**This is an offline comparison, not a playable integration or release candidate.**
The checked package is the additive union of eleven exact draft diffs, not
a merge or a game checkout. Dropping a file, adding one, substituting an
older variant or changing a byte fails the static match. No Jobs, installs,
webhooks, gameplay, signing or APK work are involved.

## Reproduce without building

Review this folder at its immutable evidence commit first; it is the trust
anchor, not a consumer of untrusted event payloads. Use a trusted local
Git object store with the eleven frozen sets of blobs already present and
a fresh private scratch directory outside the project. Run from this folder
on Linux with Python 3.12 and Git, replacing the two example paths:

```sh
python3 -B from_git.py /path/to/local-repository /path/to/scratch/frozen
python3 -IB verify.py /path/to/scratch/frozen
python3 -B test_gate.py /path/to/scratch/frozen -v
```

The optional export reads only the pinned blob IDs, disables lazy fetch and
Git transport, and refuses an existing destination. It does not fetch refs,
run package scripts or perform a checkout. If a local object is absent, stop;
do not substitute a branch tip. Alternatively, point the latter two commands
at a clean bundle of the listed regular files, not at a working tree. The
trusted lock has SHA-256
`5b8fc5e68126a1409be6bc048ecc4545af34be12b34c62c973233806eb9da5c6`.
Do not promote a modified lock by just updating the digest. A revision
requires fresh source comparison and independent review. The bundle must be
stationary and locally controlled during validation; this is not a sandbox
or an authenticity check for a live repository.

## Exact handoff queue

The [lock](assets.lock.json) records full parent and head SHAs, source modes,
paths, blob IDs and byte lengths. Frozen trees were compared with their own
bases, including filenames and modes, rather than summing overlapping branch
contents. All 358 paths were additions; no old path was removed or changed.

| Priority / slice | Parent | Added files | GLBs | Decision for integration owner |
|---|---|---:|---:|---|
| P0 #49 → #64 | e9421b6f → #49 | 19 + 125 | 10 + 94 | Original prototypes, then diversity. Preserve both tiers and provenance. |
| P0 #94 | #64 | 5 | 0 | Use placement bounds **before** staging. Reproduction also requires #80 and #88. |
| P1 #69 | #64 | 25 | 8 | Four material comparison pairs. Do not count as four more distinct props. |
| P1 #76 | #64 | 30 | 0 | Eight base ground sets. Keep albedo sRGB; normal and roughness linear. |
| P1 #79 / #80 / #82 | #64 | 15 / 30 / 43 | 6 / 24 / 32 | Panj studies, seasonal alternatives and props. Select states, do not stack variants. |
| P1 #88 | #64 | 43 | 0 | Offline gallery. Cross-checks heads of #64, #76, #79, #80 and #82; excludes later fixes. |
| P2 #92 | **#76** | 14 | 0 | Optional long repeat sets. Replace complete map triplets only. |
| P2 #93 | #64 | 9 | 3 | Optional ground-plant **far only** swaps. Do not load both versions together. |

Rows prioritize review, not merge order. Dependencies must be available
before a review can be replayed. J2 owns the isolated files; J1 owns any
actual staging, runtime checks or integration. If an upstream pin changes,
hold the dependent slices and retain the previous reviewed files unchanged.

## Measured offline acceptance

[Expected result](expected.json) is for 17,102,715 bytes of sources and
evidence, including 9,637,830 bytes under the asset root. Neither size is
resident memory. The replay verified all 358 blobs and re-exported a second
byte-identical bundle from a local Git store. The test suite covers a full
positive match and 11 negative controls: altered lock, same-length byte
drift, omission, extra file, stale gallery, placement mismatch, wrong LOD
source, LOD budget, wrong terrain base, incomplete material and link.

- **Mesh cost.** 87 pair records plus three alternate far meshes, not 177
  objects. One of each original near tier is 160,838 indexed triangles;
  one of each far tier is 37,584. Using the three replacements instead is
  37,992 (+408). The four #69 comparison pairs account for the difference
  from #88's 83-pair inventory. Counts are per stored primitive, not
  instanced frame totals. Gate checks sources, reduced far triangle counts
  and the declared #93 byte/triangle caps, not rendered quality.
- **Ground.** For the eight #76 triplets, the modeled full mip payload is
  1,398,528 B at ETC2 RGB8 + EAC RG11 + EAC R11. Swapping #92's silt
  and cart triplets yields 2,097,600 B (+699,072). Retaining both old and
  new forms is 2,447,232 B. The calculation includes 4×4 block rounding
  through the 1×1 mip, excludes engine overhead, and is not a device measurement.
- **Placement hold.** 24 source digests bind #94 to its actual dependencies.
  Keep the low apricot out of an unrestricted-yaw placement at 4 m: the
  reported datum margin is 0.090269 m, short of the illustrative 0.10 m
  buffer. The reference terrain interval requires at least 4.025 m after
  rounding up, *plus* integration tolerance. Use riverside willow instead
  of bank willow for the tested irrigation layout. The source check does
  not rerun collision or placement simulation.

## Stop, rollback and approval boundaries

1. Reject any source mismatch or ownership overlap. Discard the temporary
   comparison only; do not rewrite an upstream branch. Return to the exact
   reviewed base, remove the optional selection and replay the source checks.
2. In separately authorized non-APK staging, the integration owner must check
   transforms, LOD transitions in motion, both camera paths, wind and lane
   clearance on the same route before/after. Compare matched scene load and
   frame-time samples on the same device and settings if available. No live
   route, Galaxy A35 timing or FPS result is asserted by this gate.
3. **LR-085: APK authorization is always false here.** A successful test,
   earlier approval, branch creation or task completion does not authorize
   an APK. Hold all builds, exports, signing, uploads, distribution and
   release. Any future consolidated candidate requires exact combined SHA,
   review evidence, outstanding risks, rollback target and explicit owner
   approval for the specific action. No per-task APK or automatic promotion.
   The Android workflow on the frozen #64 source listens to pull requests;
   do not open a PR for this evidence until the owner-approved safety gate
   is separately established. A skip marker alone is not a safety control.
