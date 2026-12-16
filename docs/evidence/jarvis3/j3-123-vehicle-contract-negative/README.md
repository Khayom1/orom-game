# LR-123 B3 · read-only vehicle contract and stale-identity preflight

This component inspects the **sealed synthetic archive**, not a world, active store, driver, repair queue, or real vehicle. Its only admitted inspection is **COMPARE_ARCHIVED_CONSUMER_VIEWS**, within **SYNTHETIC_ARCHIVE_READ_ONLY**. It emits no sample, state changes, repair ticket, trusted permit, inventory-at-present claim, or writer admission. The existing Godot 4.6.3 readiness receipt remains detached and held. This interface-only follow-up did not re-run Godot; it verifies that preserved receipt and prior consumer artifacts as immutable inputs.

## Exact domains and admitted overlap

[contract-manifest.json](contract-manifest.json) pins published readiness 0642442ceface9157cd6e620fe55fde0f72805c9, telemetry 9553ee3ba4f9774a74732cc613b13d665ed49f58, condition envelope 9b7cbdb37500b83706dfb9fe602129b0cd6859d7, and workshop CAS 659ffd894a7335091f322a675ef22678da822ebd, plus exact pure condition and workshop sources. Replay verifies each tree, blob and SHA-256 in the read-only object database. It does not execute the CAS transaction demo or import stock code.

| Existing source | Domain and actual preflight boundary |
| --- | --- |
| Published telemetry | Only the original isolated lr122:bridge-01 trace binding. It is not a workshop alias or an envelope identity. |
| Pure condition | Portable IDs accepted syntactically, with a strict normalization contract for the supplied state. Syntax is not custody or permission. |
| Condition envelope | Its distinct fixture: domain, independent published fixture IDs and its own archived storage revision. The original CAS fixture ID is denied by the exact migration preflight, without mutation or retagging. |
| Workshop CAS | Its separate lr122:fixture- vehicle and LR122-Fixture- workshop namespaces. Vehicle/shop generation and workshop revision here are **labels from a pinned historical lab receipt**, not actual current state or parts. |

The one positive overlap uses the unchanged archived **lr122:fixture-alpha** record as input to both independently pinned **condition.validate_state** and **workshop.vehicle_view**. Exactly **schema_version, vehicle_id, components** are exposed by both and compare equal. The workshop view does not expose fuel or odometer. Pure-model defaults for profile, tank, sample cursor and numeric remainders are not evidence of their values or freshness. An isolated one-basis-point battery edit with the same ID is rejected by the comparison, and the original archived record remains byte-identical. No bridge trace is applied to that record, copied to a new ID, or used to issue a repair.

**HOLD_NO_CUSTODIAN_MAPPING** remains binding across all results. An independently authorized future custodian would have to bind the genuine vehicle, world, writer, sample/epoch and exact storage/service IDs, plus attest current condition revisions/digests, workshop and vehicle generations, corroborated parts and permission. A matching archived identifier, JSON assertion, embedded permit, profile default or syntactic validity creates none of these. No caller alias, prefix rewrite or synthetic retag can stand in for that approval.

## Local entry point and regressions

Use Python 3.11+ and a read-only local Git object store that already includes the pinned source commits. Do not use a real save as input. The entry point accepts only a small JSON argument; it never opens an arbitrary request file.

    P=prototypes/jarvis3/j3-123-vehicle-contract-negative
    T=tests/jarvis3/j3-123-vehicle-contract-negative
    D=docs/evidence/jarvis3/j3-123-vehicle-contract-negative
    python -B "$P/preflight.py" --git-dir "$EXACT_LOCAL_GIT" --describe
    REQ=$(python -B "$P/preflight.py" --git-dir "$EXACT_LOCAL_GIT" --describe | python -c 'import json,sys;print(json.dumps(json.load(sys.stdin)["example_archived_request"]))')
    python -B "$P/preflight.py" --git-dir "$EXACT_LOCAL_GIT" --request-json "$REQ"
    python -B "$T/replay_matrix.py" --git-dir "$EXACT_LOCAL_GIT" | cmp "$D/receipt.json" -
    python -BO "$T/replay_matrix.py" --git-dir "$EXACT_LOCAL_GIT" | cmp "$D/receipt.json" -
    python -B -m unittest discover -s "$T" -p 'test_*.py' -v

The matrix runs the real CLI and independently verifies its in-memory read-only result. It records 46 cases: **45 exact HOLD / exit 2** and one read-only archive overlap / exit 0. It covers wire shape, duplicate fields, missing scope/evidence/version, stale and unattested generation/revision, tampered digests, contradictory IDs, explicit attempted aliases, claim of a writer/permit/real parts, and requests to mutate. Normal and optimized replay must match the [receipt](receipt.json) byte for byte.
