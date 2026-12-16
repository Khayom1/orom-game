# Offline J2 intake fixture · LR-084 / LR-085

Run `python3 -I -B test_intake.py` in this directory. Python 3.10+,
standard library only. The 13 deterministic tests need no checkout of
game assets or services. No event, file, command, token or identity is
read from a caller. The script does not listen, request, dispatch, build
or publish anything.

## What the model checks

- The signal is only a hint. Mock actor, same-repository head, dedicated
  channel, source, branch and verified provenance are checked separately.
  Comments, status writes, unknown identities and forks fail closed.
- Only two inert fixture labels, the J2 evidence scope, a valid request ID
  and a single asset-review action are admitted. A build, export, signing,
  publication, distribution or release action is outside this model, even
  if a label calls it approved. No model result constitutes APK approval.
- A claim is an append-only queue marker keyed by request ID and the
  SHA-256 of its owner wording. The rest of the accepted schema is fixed.
  A new ledger tip or redelivery does not authorize another claim. An old
  signal cannot authorize a changed revision. Reverting to previously
  claimed wording requires manual reconciliation, not an automatic rerun.
- Interleaved writers exercise a simulated snapshot lease, retry after a
  concurrent status append, and deduplication after a lost acknowledgment.
  Three failed attempts defer to a separate poll. Event admission is
  limited to three hints per sliding 60 synthetic ticks, not an operational
  service quota. Polls have their own route and share the same claim check.
- Event intake is disabled by default. Toggling it off before compare
  prevents the simulated write. Preserve the claim history and continue
  polling after disable; restoring hints must not replay earlier claims.

## What is *not* validated

The mock provenance labels are test assumptions, not authentication.
No webhook, delivery, sender attestation, repository permission, actual
concurrency, durable scheduling, process-crash guarantees, cost, latency,
mobile performance or in-game behavior is measured. The fixture tests
pre-typed records, not an input parser or real provider payloads. No raw
request text is interpreted. There is no consumer for the synthetic queue.

Keep live events off until a provider can establish the actual actor
independently of display text, PR authorship and shared automation accounts.
A future owner-authorized isolated trial would also require a non-build
channel, authenticated immutable source and current-tip checks, protected
append and readback, durable deduplication, a tested kill switch, a measured
real receipt and a proven polling fallback. Disable only the experimental
route on ambiguity; do not delete history or cancel fallback polling.
Never open or modify a build-capable PR for this fixture.
