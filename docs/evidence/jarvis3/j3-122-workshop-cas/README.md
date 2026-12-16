# LR-122: atomic workshop custody fixture

A standalone writer adapter around the exact published LR-119 workshop,
`f66511f0df7e6617e4b2ff59b06ca69c30667ddb`. It validates the pinned parent
and workshop Git blob/SHA-256 before importing its code. This branch neither
reimplements service behavior nor edits the producer. All rows belong to a
disposable, local SQLite database that allows only explicit synthetic fixture
identifiers. No real saves, upgraded save format, user authorization, mechanic
authority, payment, inventory service, network or UI is included.

## Transaction boundary

1. An explicit **fixture** admission invokes the pinned quote and start functions
   with synthetic time and current snapshots. It records the exact engine
   source pin, vehicle/shop identity, snapshot hashes, row generations, stock
   revision and workshop order. Admission reserves and spends nothing.
2. Submission accepts a recorded custody ID with its evidence hash and an
   idempotency token. It locks the disposable database with `BEGIN IMMEDIATE`,
   rechecks closure/staff, generations, identity, revision and evidence,
   and calls the pinned completion API. Both updates compare exact old bytes
   and generations in their SQL predicates. The adapter verifies that the
   candidate changes selected components and debits only quoted parts.
3. Vehicle row, stock row and committed receipt are written in one transaction.
   The unique receipt constraints cover both token and custody. A retry with
   the same token and identical intent gets the stored receipt, even if a
   later time is supplied. A missing or forged custody, mismatched intent, a
   second token for a consumed order, stale revisions or unready work reject
   without partial application. A previously failed token is reusable.
4. If a competing order or close/reopen changes an accepted snapshot, the
   losing order must quote again. The fixture does not reserve parts or
   silently rebase. Receipt hashes bind data, **not authority**. The future host
   owns authenticated order custody, monotonic clock/staff/player authorization
   and a production durability, concurrency, migration and recovery design.
   Exactly-once behavior is for committed rows in this fixture database and
   does not claim distributed delivery, process-crash recovery, external
   side effects, or retention after fixture cleanup.

## Evidence and replay

The source contains three explicit test failure points: after vehicle write,
after stock write, and after inserting the receipt. Each injected failure
rolls back all records; a subsequent retry produces a single committed
settlement. A deterministic recorded demonstration starts with battery
condition 1,600 and one battery in stock; it first rolls back a fault after
the stock write and then commits 9,850 condition and zero batteries. Unrelated
stock, fuel (33,001 mL), mileage, metadata and other components are unchanged.

23 real tests pass both with normal Python and with `-O`. Four tests release
two writers using a thread barrier and independent SQLite connections:
same-token retries, two tokens for one custody, two vehicles with one scarce
part, and one vehicle with two workshops. They test race outcomes, not which
writer is scheduled first. Those four concurrent test cases also passed 25
repetitions each (100 race checks). No physical vehicle, engine run, stock game,
Android, CI or deployment is part of this fixture.

With Python 3.10+ and a local Git directory containing the pinned object,
from this branch root:

```sh
s=j3-122-workshop-cas
export OROM_LR122_GIT_DIR=/path/to/local/source-repository/.git
python -B "prototypes/jarvis3/$s/workshop_cas.py" --git-dir "$OROM_LR122_GIT_DIR"
python -B "tests/jarvis3/$s/test_workshop_cas.py"
python -BO "tests/jarvis3/$s/test_workshop_cas.py"
```

The CLI result matches the committed synthetic demo receipt byte-for-byte.
It emits only JSON to stdout and uses the supplied Git directory solely to
read exact source objects.
