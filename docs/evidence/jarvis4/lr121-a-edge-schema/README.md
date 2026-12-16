# LR-121 A · proposed origin-stamped context edge

**Keep the published touch counter out of the actionable path.** The minimum
additional contract is an ordered, origin-stamped down/terminal pair plus a
global revoke barrier. This is an integration prerequisite, not a new router or
runtime adapter. All output of the existing interaction probe remains a preview.

## What the exact sources establish

- [Native adapter, f6b0717c lines 14–23](https://github.com/Khayom1/orom-game/blob/f6b0717ca54425ebd024bdd59ce90c47f6944717/tools/jarvis4/lr121-a-native-touch/native_touch_input.gd#L14-L23)
  separates native/emulated keys by device and index. Its [focus/lifecycle path,
  lines 31–74](https://github.com/Khayom1/orom-game/blob/f6b0717ca54425ebd024bdd59ce90c47f6944717/tools/jarvis4/lr121-a-native-touch/native_touch_input.gd#L31-L74)
  clears stale owners when a platform stream resets. The [input path, lines 88–107](https://github.com/Khayom1/orom-game/blob/f6b0717ca54425ebd024bdd59ce90c47f6944717/tools/jarvis4/lr121-a-native-touch/native_touch_input.gd#L88-L107)
  passes key, position and cancel/gate state to `finish`; it provides no native
  gesture identity on an Up.
- [Router f6b0717c, lines 160–180](https://github.com/Khayom1/orom-game/blob/f6b0717ca54425ebd024bdd59ce90c47f6944717/tools/jarvis4/lr121-a-native-touch/touch_router.gd#L160-L180)
  matches a terminal to the current key owner and its current hit box.
  [Lines 190–212](https://github.com/Khayom1/orom-game/blob/f6b0717ca54425ebd024bdd59ce90c47f6944717/tools/jarvis4/lr121-a-native-touch/touch_router.gd#L190-L212)
  deliberately allow reuse after a platform reset and drain only an aggregate.
  Geometry/internal cancellation retaining a tombstone is a different case.
- [Probe 16cd6348, lines 31–77](https://github.com/Khayom1/orom-game/blob/16cd6348667a25aecfeb328b765efb511df30a8c/tools/jarvis4/lr121-a-interaction-probe/interaction_probe.gd#L31-L77)
  rejects the honestly stamped stale serial. It cannot distinguish a late
  terminal that a caller incorrectly labels with the new serial. Lines 80–110
  keep confirmation explicit and expose `revoke()` to retire a pending dialog
  even after the router has stopped owning the finger.

The witness injects **old Down → focus out/in → new Down with same key → old
Up inside context hit box → new Up**. The old Up increments the exact published
fixture's context counter once. Its observable fields are identical to the new
Up fields used by that adapter. An honestly attributed old serial produces no
preview from the probe; substituting the active serial does. No platform reorder
is claimed to occur on Android/A35; this is evidence of indistinguishability
*if* that ordering occurs, not a stock-game or device defect report.

## Schema proposal (not implemented)

Small typed in-process packet, immutable after ingress:

| Field | Value / producer obligation |
| --- | --- |
| `version` | Integer 1, not a truthy equivalent. |
| `kind`, `role` | Literal strings: `down`, `tap` or `cancel`; only `context` in this lane. |
| `contact` | Nonnegative, device-scoped touch key. It is a coordinate-stream identity, not a gesture or player identity. |
| `serial`, `origin_epoch` | Positive strictly increasing accepted-down serial, not reset within one bridge lifetime; nonnegative stream generation captured at origin. Terminal carries the *same assignment*, not reconstructed from whichever owner is current at delivery. |
| `layout_rev`, `inside` | Nonnegative hit-geometry revision, strict boolean hit verdict. Layout revision and owner/hit must agree with the claim for positive terminal. Cancel never proposes. Identical geometry need not advance the revision. |
| `time_ms` | Nonnegative integer from one monotonic clock. Positive evidence is paired synchronously with the owning input edge. A delayed packet does not become fresh by overwriting its time or resampling now. |

“Paired synchronously” means the adapter takes one timestamp for the event and
the live evidence collected with it, not that two independent clock reads will
always match. Do not add a world lookup to this proposed producer. An authorized
future policy consumer would supply validated current target/hand evidence.
Producer-side accepted ownership and a verifiable creation stamp are required;
a consumer cannot authenticate an arbitrary packet by checking these fields.

**Production rules:**

1. Publish a down only after the router really accepts CONTEXT ownership.
   Publish a positive tap only if a trusted ingress can associate the terminal
   with that original down and the ownership/hit check survives. An aggregate
   count, a key alone, or a lookup performed when dequeuing an ambiguous
   terminal is not that evidence. Preserve the originating tuple even if an
   already stamped message is queued.
2. On focus/platform reset, advance the stream epoch and revoke before resuming
   positive routing. On modal/gate close, hide, viewport or hit-layout change,
   revoke synchronously as well; a geometry change advances its own revision.
   Revoke must clear both local gesture and pending confirmation. Old callbacks
   cannot be upgraded with current epoch/serial/timestamp.
3. If ingress has no independent origin stamp or reliable fresh-stream barrier
   after a reset, suppress positive context for ambiguous reused keys. A new
   Down and a newly read timestamp alone do not prove an old Up belongs to it.
   No blind wait duration or “drop the first Up” heuristic is accepted as proof.
   Availability under that platform condition remains open until a device or
   documented ingress contract establishes how to distinguish it.
4. Dialog input remains a separate affirmative decision on the same live
   binding; never route a touch tap as confirmation. No new bridge replaces
   the existing one. An authorized runtime adapter and device acceptance are
   separate follow-on steps.

## Reproduction and scope

From the directory containing this package's `tests/` and `docs/`, provide
a local git checkout already containing both exact commits. No fetch, remote
write, game build or APK is performed.

    sha256sum -c docs/evidence/jarvis4/lr121-a-edge-schema/SHA256SUMS
    python3 tests/jarvis4/lr121-a-edge-schema/run_boundary.py --repo <local-checkout>

The runner verifies individual SHA-256 hashes of four published sources and
copies them alongside the test into a disposable Godot project. **Godot
4.8.stable.official.6b1d9928d**, 2026-12-16 UTC: **52 assertions passed**. The
schema oracle is test-only and gets a separate trusted-origin double. It denies
unknown/relabelled origin, cross-epoch, aggregate, malformed, stale geometry/time
and replayed dialog input. The positive controls require truthful origination.
The probe bytes tested match the frozen author manifest. No writes to frozen
trees, 4.6.3 run, physical touch, integrated runtime experiment, or device claim.
