# OROM LR-122 / J2 · public evidence, read-only workshop status

This is a disconnected regression fixture, not the game or a shared adapter. Its only positive output is a **display label**. It cannot enable an inquiry, booking, quote, start, save, or payment, establish that a mechanic is present, or mark a handoff ready. Its clock and route stamps are invented fixture labels, not authority or real freshness.

## Exact public inputs

The 11 read-only files in public/ are byte-for-byte copies from the listed pinned commits. The replay checks the lengths, SHA-256 values and raw Git blob identities against public-pins.json, never against a moving branch.

- [J2/J3 civic boundary, c328129d](https://github.com/Khayom1/orom-game/commit/c328129d8aadfc373ac56bed4e9bca615881ae2a): Chashmasor can report generic open/staff-present when only Nigina, the fictional tea host, is at work. Somon, the mechanic, is on break. The separately published J2/J3 test shows why that generic Boolean is not a quote gate.
- [J2 workshop geometry v1.1, 0bf38a35](https://github.com/Khayom1/orom-game/commit/0bf38a352e23b43bdad57c32859eab4696767d18): even a positive geometry sample remains symbolic, with no observed epoch, accepted producer, live-source authority or native clearance.
- [J4 display probe, 421ceb1f](https://github.com/Khayom1/orom-game/commit/421ceb1f736620af82dac232edcaa4c8f927a877): 36 fields from its redacted fixture match J2's published original. The exact source keeps diagnostic visibility separate from admission and cannot select its enabled demo in this path.
- [J3 mock producer, f66511f](https://github.com/Khayom1/orom-game/commit/f66511f0df7e6617e4b2ff59b06ca69c30667ddb): parsed as archival source only; its read-only diagnosis can list informational choices independently from CLOSED or UNSTAFFED. No J3 function was imported or invoked.

## Contract and replay

A valid request names one exact workshop read-only route, its site/service IDs and a bounded integer fixture epoch. The record's envelope and nested source identifiers must agree; future and stale epochs do not count as current. Same-epoch samples are not cached and do not prove producer freshness even when their values agree. Missing, forged, mis-tagged, contradictory or extra fields fail closed. The status views distinguish exact closed hours, known tea-only/no mechanic, a generic staff signal, a symbolic source candidate and unavailable evidence. A separately typed, matching, read-only diagnostic flag can be shown with a held service, but never authorizes anything. A stale/mismatched diagnostic is itself hidden. All output flags for real actions and verified staff are immutable false values.

~~~sh
set -e -o pipefail
for flags in -IB -IOB; do
  python3 "$flags" replay.py | cmp - source-replay.json
done
~~~

The replay includes **409 views / 909 checked assertions** (including 409 no-grant invariants). It runs no network, game, native process, J4 UI, J3 transaction, inventory/profile read, CI, APK or device. No actual availability, appointments, repairs or diagnostic work are performed. Integration remains held; an independent implementation may reuse these negative acceptance vectors but cannot take the fixture as an authority.

