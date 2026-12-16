# LR‑113‑B / LR‑116 · Continue pose v3, signed JSON zero

**Source-only successor. HOLD for native adoption, mounts and writers.**
Only in-memory synthetic geometry is in scope. There is no file path for a
checkpoint, game hook, migration, automatic Continue, relocation or release.
Preserve the original world, data, slot and pose. The underlying game and
the v1, v2 and independent-peer freezes are untouched.

## Reproduced v2 discrepancy

The fleet witness uses all twelve binary32 words per car, including zero
signs. The Python JSON decoder turned the valid raw integer token `-0` into
a positive integer zero, although it retained the negative sign for `-0.0`
and `-0e0`. All 18 zero-valued fleet words disagreed: 17 false source fits
on positive-zero words, one false source refusal on a negative-zero word
(pickup basis column 0, component 2). None ever granted runtime authority.

The projection-only decoder now preserves that single integer spelling as
negative floating zero. Other integers stay integers; duplicate, invalid,
overflow and nonfinite input still holds. The pinned source and reference
readers retain their old parsing. The schema and policy end in `/3` and
the new declaration names the signed-zero rule. A v2 record is never accepted
as current. Finite decimal float tokens still go through binary64 and then
binary32; there is no promise of direct exact-decimal-to-binary32 rounding or
of bit identity with native engine Euler-angle conversion.

## Evidence

- Hash-bound six-file v2 and three-file independent peer manifests. The
  verifier reconstructs and checks all four predecessor spellings at each
  of 18 zero words (72 calls). No peer code is executed.
- 180 v3 sign/alias cases: ten raw JSON tokens at each position, including
  signed zero expressed as an integer, fraction or exponent, and values that
  round to zero in binary32. Four near-midpoint cases preserve the documented
  binary64 interpretation. Invalid lexical, version, cargo and stale-record
  controls remain held.
- Original 19 public stock and 17 reference preimages including the six raw
  authored geometry inputs are still required. The original 82 projection
  and 40 preimage refusals replay unchanged. All 96 adjacent-word differences,
  48 same-word aliases and 18 zero-sign flips retain the expected outcome.
- The six lifted player-axis source-wall intersections and five dry source
  witnesses are unchanged; +0.06 m applies only to the player. Four exact
  ordered nominal synthetic transforms, closed panels and an explicit empty
  pickup manifest are necessary. A small drift cannot mask a later vehicle's
  wall hits. A source fit still says `native_adoption_authorized: false`.

## Reproduce

Use the fixed reviewed layout with both predecessor packages, the v2 peer,
the staged #90 preimages and the existing frozen geometry references.

```sh
sha256sum -c SHA256SUMS
python3 -IB review_pose.py | cmp - handoff/evidence.json
python3 -IOB review_pose.py | cmp - handoff/evidence.json
python3 -IB review_pose.py --version-record | cmp - handoff/source-version.json
```

These are distinct synthetic inputs to a source checker, not a play session. A new independent
peer and appropriate native evidence remain separate gates. No save, profile,
Godot, CI, APK, external service or device was used.
