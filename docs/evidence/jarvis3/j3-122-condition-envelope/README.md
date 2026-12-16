# LR-122 · Portable condition storage envelope

This isolated migration-readiness prototype maps only a known synthetic
fixture format into a new neutral versioned condition envelope. It
produces an all-or-none update candidate. It does not mutate a mounted
store, create a runtime adapter, read or migrate real game saves, or
decide whether a person owns a vehicle or may drive it. `OROMWORLD2`
(and unknown `OROMWORLD*` format markers) is an explicit hold, not an
invitation to parse a game profile.

## Exact input

The module loads the [LR-119 condition codec](https://github.com/Khayom1/orom-game/blob/d1b37f195c881225d904aa9166df660dc6d450f8/prototypes/jarvis3/j3-119-vehicle-condition/vehicle_condition.py)
at producer commit `d1b37f195c881225d904aa9166df660dc6d450f8`,
tree `51521288b4208d92c6c4124bcd86d3702448d257`, Git blob
`df3f29b0b07bd6a084b621e4492b46a54d2b66fe`, SHA-256
`d719f5c9ee4d157c95a79b63a20bf4a035caba2938f8f27846391e66069303d1`.
The bytes are pinned before compilation; no replacement/fallback codec
is accepted. Replay independently verifies producer parent/tree/blob
from a read-only local Git object database and uses the actual model.

## Formats and authority

- **Input.** `orom.synthetic-condition-fixture/0` with literal
  `origin: SYNTHETIC_LOCAL_FIXTURE_ONLY`, dataset and stable vehicle IDs
  starting `fixture:`, exact fixture revision, explicit ordered ID array,
  and complete corresponding v1 condition records. No implicit sorting,
  deduplication, rekeying or initialization of missing odometer, fuel,
  residual or condition fields. The v1 codec normally accepts a minimal
  fresh state; this boundary deliberately refuses such partial persisted
  records. Inert metadata is limited to `extensions.labels` and
  `extensions.comment`; unrecognized data is refused, not silently
  stripped or upgraded.
- **Envelope candidate.** `orom.synthetic-condition-envelope/1` containing
  exact source fixture digest/revision, producer identity, storage revision,
  prior payload digest and unchanged record order. The wrapper includes
  canonical payload SHA-256. Canonical JSON sorts object keys, keeps list
  order, uses UTF-8 and preserves portable-range integers without floats or
  duplicate JSON keys. The lab envelope accepts at most 48 records and
  256 KiB.
- **Transaction candidate.** `orom.synthetic-condition-transaction/1`
  binds expected dataset, storage revision, whole prior payload digest and
  each expected row digest. Every replacement is validated before any
  candidate is returned. An invalid second edit, partial batch, duplicate
  or changed ID, cursor regression, unknown schema or stale revision/hash
  refuses the whole batch. Successful candidates add one revision, bind
  the prior digest and leave untouched records byte-identical.
- **Authority.** Rights, user save, device or native admission fields are
  rejected. A replacement cannot retag a vehicle or change its profile or
  tank. This establishes local consistency and optimistic concurrency
  constraints only. A hash is not a signature: someone choosing both their
  evidence and its purported independent digest has not proved custody.
  Two callers can derive valid candidates from the same uncommitted input;
  neither is automatically persisted. A separately authorized storage owner
  would have to enforce the current revision and digest at durable commit.
  This is not a durable OS transaction, a game migration approval,
  independent evidence of repairs, or physical device verification.

## Reproduce and inspect

Python 3.10+ standard library, and a read-only local Git object database
holding the exact producer. The following uses a temporary copy of its
published source, never any player profile.

```sh
slug=j3-122-condition-envelope
ev="docs/evidence/jarvis3/$slug"
ptr=prototypes/jarvis3/j3-119-vehicle-condition/vehicle_condition.py
tmp=$(mktemp -d)
git --git-dir="$EXACT_LOCAL_GIT" show "d1b37f195c881225d904aa9166df660dc6d450f8:$ptr" > "$tmp/vehicle_condition.py"
export OROM_CONDITION_MODULE="$tmp/vehicle_condition.py"
export PYTHONDONTWRITEBYTECODE=1
python -IB "tests/jarvis3/$slug/test_condition_envelope.py"
python -IOB "tests/jarvis3/$slug/test_condition_envelope.py"
python -IB "$ev/replay.py" --producer-git "$EXACT_LOCAL_GIT" | cmp "$ev/receipt.json" -
python -IOB "$ev/replay.py" --producer-git "$EXACT_LOCAL_GIT" | cmp "$ev/receipt.json" -
```

Public CLI operations after `condition_envelope.py --condition-module SOURCE`:
`migrate-synthetic FIXTURE --expected-revision N --expected-sha256 SHA`;
`verify-synthetic ENVELOPE --expected-revision N --expected-sha256 SHA`;
`apply-synthetic ENVELOPE BATCH`. Pass only explicit synthetic fixtures.
Every CLI input (including the codec path) must be an unbuffered regular file;
stdin and symlink paths are not accepted. A first read of exactly 10 bytes
rejects native magic before a body read. If those bytes could be an incomplete
native marker after a BOM, quote or ASCII whitespace, the preflight reads only
one extra byte at a time, limited to 128 leading bytes before refusing the
ambiguous prefix. Tests spy on reads: plain native magic consumes 10 bytes;
padded variants stop within the marker with zero native body bytes read.
A JSON sample using an unsupported schema or declaring an OROMWORLD magic
is also held after parsing, never upgraded. The result is a candidate
on stdout, not a named write. Failure emits a
hold reason to stderr and exits 2 with no partial candidate. Expected
hashes are canonical SHA-256 of the original fixture (migration) or
canonical payload (verify/apply), not a pretty-printed wrapper file hash.

### Verified detached result

21 tests passed in both Python modes, including public CLI, producer tamper,
unknown/partial schema, legacy marker, rights/device claims, multi-edit
rollback, same-revision digest conflict and stale replay. Replay receipts
match byte-for-byte. The three-ID fixture preserves deliberately
nonalphabetical order. One actual **synthetic model** telemetry step and
one chosen test replacement advance two records from envelope revision 0
to 1 while the unrelated third stays byte-identical. The synthetic model
recorded 8,000 m and 1,083 mL used, not a persisted game observation. Nine
explicit negative receipt probes held, including an invalid second edit
returning no partial candidate. No real/test game save, native mount, APK
or device run is involved.
