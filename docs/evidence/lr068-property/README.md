# LR-068 · Household property authority, review-only first slice

**No game or save integration.** The index projects proven source links and
preserves explicit unknowns. It is not a declaration of land title, occupied
plots, verified livestock ownership, working pens, daily routines or a
playable 40-household village. `--require-playable` deliberately fails.

## Authority boundary

| Input | Exact source | What it can establish here |
|---|---|---|
| Review base and homes | [#56](https://github.com/Khayom1/orom-game/pull/56), `c2c9b748545d8a0ff95885ccc45084968d1d7022` | All 40 persistent roster IDs, 9 existing legacy homes, 2 linked Bogiston pilot homes and actor registries; 29 awaiting placement |
| Separate fleet review | [#38](https://github.com/Khayom1/orom-game/pull/38), `f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8` | 3 private resident/vehicle/home matches, one shared beach car, 17 community parked IDs; not a merged #56 fleet |
| Separate livestock plan | [#61](https://github.com/Khayom1/orom-game/pull/61), `2618c9a357dc02066c126d130999efbb51bd38a7` | 12 prospective caretaker/household records, 16 planned groups and 48 planned animals; **zero** verified LR‑060 property assignments |

The existing legacy definitions are scope-bound source claims, not a replay of
every house on this branch. The two Bogiston pilot home records inherit the
separate #56 review evidence. `p023` is **awaiting placement** in this exact
roster; #63 work remains separate and cannot silently promote that row.
The property index has no parcel boundaries or rights evidence: site names,
yards, roads, district bounds and common rivers do not confer land title.
No vehicle assignment to the holder of an NPC loan, a beach slot or the pool
is inferred. All 37 rows without a sourced private car use “no private vehicle
evidence,” not fabricated ownership or a claim of no possible access.

Sourced private assignments are `family_01_car → navruz/home_01`,
`family_03_car → bahrom/home_03`, and
`bogiston_pickup → bog_aziz/bog_home_03`. Planned livestock counts are grouped
by age on the existing #61 group/shelter identifiers. No animals, new IDs,
plans already owned by other workers, histories, occupations, schedules,
land or possessions are created by the validator. The existing runtime and
all save IDs remain unchanged.

## Enforceable checks and reproduction

`tools/check_lr068_property.py` reads only nine explicit file/blob pairs
from three pinned commits (no network, no dynamic GDScript execution).
Layout properties and roster/site/identity relationships are checked before
comparing the generated JSON to the reviewed index. The snapshot stage files
can be used read-only offline; each still requires the exact recorded Git blob
identity. Tampering with the index's declared pins or gate status is rejected.

With the pinned commits in the local Git object database:

```sh
python3 -B tools/check_lr068_property.py
python3 -B tests/test_lr068_property.py -v
python3 -B tools/check_lr068_property.py --require-playable
```

If these review commits aren't materialized in one checkout, stage the exact
source file bytes under an offline directory using names `LABEL.txt` from
`PINS`, then pass `--evidence-dir` or `LR068_EVIDENCE_DIR` to the test suite.
Ordinary validation exits **0** for the accurate **incomplete** index, **2**
for malformed, missing or untrusted inputs, and **3** on the explicit
playable gate when authority is still incomplete. No process writes the input
files; `--print-index` writes a canonical projection to stdout only.

**Observed:** all nine source blobs matched and all **14 offline tests passed**.
Negative cases deliberately include unapproved p023, duplicate identities and
homes, wrong owners or sites, private copies of beach/pool IDs, unsupported
owned land/resources and premature livestock activation. No new Godot
fixture, combined work, mobile FPS, signed APK or approval is asserted here.

Remaining evidence: real linked setups for the 29 unplaced homes, separate
reviewed parcel boundaries/rights, meaningful functional pens and owned
animals, a single integrated fleet/household authority candidate and actual
save/reload, calendar consistency, normal-play and handset checks.
