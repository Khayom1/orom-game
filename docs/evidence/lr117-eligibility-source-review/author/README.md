# LR-117 · Fictional driving eligibility, synthetic-only v1.1

**Do not promote.** The stock cross-cut property result stays held. The earlier 11-linked-home property index still pins the older roster; the newer roster has 12 linked homes and moves `household_p023` from the planned `p023` plot to `bog_infill_03`. The source-only result is byte-identical to v1 and still exits 2. No ownership, driving eligibility, parking, service, passenger booking, dispatch or payment is activated. No integration, native scene, saves, live IDs, CI/APK, or stock/J3/J4/SC001 files were changed.

## What changed in the synthetic contract

1. **Disjoint identifiers.** The v1.1 synthetic API requires `sim117_` on every entity/record ID and reference: actors, households, sites, cars, operators, pools, bays, routes, grants, issuer IDs, reservations and fallback records. Bare stock IDs, foreign fixture prefixes, live audience and the old wire schema are rejected. The separate read-only source audit keeps unmodified historical identifiers as evidence and has no bridge to the synthetic API. Looking like a prefixed stock name does not create an alias or an authority right.
2. **Known consent throughout the interval.** Exactly one matching full interval grant is required for a drive candidate. A matching explicit denial or unknown authorization overlapping any part of the requested interval vetoes a longer positive grant. Matching means role/mode, current typed holder, actor, vehicle and exact endpoints. Other scopes and intervals that only touch a boundary are not vetoes. Evaluations use half-open absolute simulated minutes; malformed or untyped intervals are rejected.
3. **Explicit compatible alternative time.** A confirmed walk or passenger witness declares both its evidence window and its exact separate `movement_window`, with the same requested purpose and endpoints. It only suggests that supplied movement if one confirmed compatible routine covers the whole movement with no conflict. Work, family, rest, unassigned, unknown, denied, missing or overlapping incompatible routines never silently allow a fallback. A later movement can be suggested only when expressly supplied and separately schedule-approved; the model does not invent another time. Conflict arbitration compares actual alternative movement intervals against each other and valid drives, and touching intervals remain nonoverlapping. These are still synthetic suggestions, not a seat booking, route instruction or transport service.

A routine now includes tri-state `confirmed`; only explicit `true` warrants treating its compatible interval as evidence. A fallback also includes `purpose` and `movement_window`; old packets do not silently upgrade. Other rights and source records remain unchanged. A drive/fallback suggestion is not any action, and all action/authority flags remain false.

## Shell-only evidence

All 52 original exact test method bodies were re-executed through an **explicit test-only adapter** that namespaces fixture IDs, marks the old deliberate schedule inputs as confirmed, and expresses the originally requested movement interval. The adapter is not shipped in the policy or callable from its CLI. The successor also completed 69 named checks, 1,395 interval/status controls, 360 identifier field negatives and separate malformed/omitted evidence cases. Both standard and optimized interpreter replays produce the same canonical bytes. The dimensions under review are modeled only.

The unchanged source evidence has 84 adults with unknown eligibility, 75 under-18 false under a fictional rule, four transport and two minibus occupations without rights, and three stock private source relations without grants. Historical #38 contains 17 pool bays and 21 visits-counted placements, not a live combined fleet. No current mobility service is inferred.

```sh
set -eu
sha256sum -c SHA256SUMS
python3 -IB tests/j2/lr117/test_successor.py | cmp - tests/j2/lr117/evidence/test-result.json
python3 -IOB tests/j2/lr117/test_successor.py | cmp - tests/j2/lr117/evidence/test-result.json
```

The prior author freeze and independent peer freeze are unchanged; a successor peer review is pending. Reported launch selection: `gpt-6.3-astra` / `persistent`, not a separate internal/billing attestation.
