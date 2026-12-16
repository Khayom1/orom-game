# OROM LR-125 · fictional inventory key and custody, lane 5

**Detached portable source contract.** This implements the [owner's LR-125 lane 5](https://github.com/Khayom1/orom-game/commit/9108b5c0b56a49be9161e50a3b7c43d59baf3a71), whose pinned ledger blob is 269a52aa96b71bce4f921a20123344a445683d71. Nothing is mounted in OROM. There are no real keys, vehicle commands, identity/profile records, devices, network calls, storage calls, or live effects here.

## What the model does

- A bounded policy has a unique registered fictional key for each stable vehicle ID. Both key and vehicle are checked alongside the single registered owner/custodian. The fixture uses the three opaque Fleet lane 4 IDs already agreed. The key module accepts **no plate, appearance, location, inferred owner or authorized-driver hints**. Two similar vehicles are simply different IDs. Transfer, borrowing, dropping, copying and delegation always hold, even if requested by the owner.
- Every successful intent preserves the inventory bijection. Taking out and pocketing are temporary presentation states of the **same** key, not item creation/destruction. Sleeping, boarding, exiting and successful fictional start restore the appropriate held key to its owner's pocket. Sleeping cannot silently remove a seated owner; the ordinary state projection must already be unseated. Wake, exit, and explicit end-session preserve ownership. The start field is a toy Boolean session marker, never a control, mechanical state, movement or remote procedure.
- All requests compare the exact immutable current state object, world, epoch and revision. One batch emits an immutable candidate or holds unchanged: duplicate/competing intents on any shared actor, key or vehicle hold the entire batch; disjoint owners can advance together deterministically. Actor seat and vehicle occupant change together. Two separate projections supplied the same current cut can yield alternative candidates. **No durable or live commit is implemented**; an authorized future host would have to apply at most one under its own atomic compare-and-swap and rebase subsequent proposals. The tests verify that reusing the old cut against the projected successor fails.
- The presentation accessor returns only strictly typed current toy hand cues, never an action or a reference to a UI node. Cue state cannot unlock/start anything. A future J4 renderer can translate the permitted show/pocket labels to its own purely presentational motion; this packet does not install, invoke, or grant that integration. J3 vehicle mechanics are not called or changed.

## Versioned saves without a save system

Version 2 is a bounded canonical byte envelope with fixture registry, world/revision, actor rest/seat, vehicle marker and explicit key owner/slot. A synthetic version 1 envelope from **this model only** lacks the visual slot: it reads as pocket custody. Exporting v1 with a key visibly in hand is refused instead of silently losing that state. No prior/native save format is implied.

Readback takes exact bytes plus the caller's **detached fixture** expected digest/revision/floor, optionally the active immutable state. It refuses duplicates, missing/foreign ownership, unknown keys/versions, incorrectly typed fields and corrupted relationships, non-canonical input, stale data, and disagreeing same-revision data. Identical same-revision data cannot replace an existing cut. Accepted new data is always a detached candidate; even a digest match is not a signature, producer authority, write, or evidence of the latest live save. A new identical readback object never legitimizes an intent still anchored to the old object.

## Verified portable replay

Both modes match **1,175 named assertions**, including 48 owner/key/vehicle matching checks, 15 race checks, malformed/old save controls, 10 unique semantic states / 100 action edges / 25 successful candidate edges, and seven simulated custody/checkpoint/load cycles. Numbers are inert test bookkeeping, not gameplay, device, or runtime performance.

~~~sh
set -e -o pipefail
sha256sum -c SHA256SUMS
for f in -IB -IOB; do python3 "$f" replay.py | cmp - source-replay.json; done
~~~

Independent source review and all authority, native, profile/save integration, J3/J4 mounting, APK, CI and release remain held. No paid service or external writes are involved.

