# OROM LR-113-A · detached swim/visual ownership boundary

**The exact raw producers do not join.** The accepted J2 swim v1.1 source cannot authorize a J3 action, and J3's visual swim or seat readback cannot grant water membership, swimming, player state, seat occupancy/mounting, movement, camera, controls, effects, or persistent changes. No integration or native activation is proposed by this packet.

## Exact evidence, not a retag

- J2 is the reviewed, published-byte-equivalent LR-113 swim v1.1 classifier (4f8e51cb…). Its output acknowledges only a detached fixture. The history identifies receiver, world, epoch, role and a strictly contiguous logical tick. This is not authority for a scene or actor.
- J3 is the [exact LR-123 C5 source commit](https://github.com/Khayom1/orom-game/commit/603fa29c489ac322b9cd8bd7e84c32725943a54d). Its visual input uses host-set integer fixture ID and revision, positive increasing frame sequence, local geometry sequence, delta in microseconds and increasing command token. The readback carries stage, status, fault, last sequence, token, fixture, phase and actor-local contact bits **but not the revision or J2's receiver/world/epoch/role**. Its water plane is actor-local; J2 decides against authored world water and a separate bed. There is no producer crosswalk or shared fixture stamp, and J3 permits increasing sequence gaps that J2 history forbids. Equal numbers, similar labels or a populated contact list do not fix this.
- The included base64 evidence is five exact public source/readback/receipt preimages, verified by SHA‑1 Git blob and SHA‑256. At acquisition, each full added-file diff at the pinned commit matched the independently fetched base64 bytes. The original source and all prior freezes remain unchanged. The replay checks the recorded source bytes offline; it does not rerun the J3 native receipt or access a services account.

## Disconnected test and ownership

The toy fixture predeclares two **separate** scopes, with distinct J2 actor/role/epoch and J3 ID/revision, before independently replaying exact source methods. One shared in-memory sample identity and a previous sample of that same fixture are required; the J2 tick and J3 sequence are independently verified, not converted. The only exception to silence is the fixed string `toy_swim_pose_agrees` for current accepted J2 swim evidence plus a fresh, steady and quiet C5 swimming presentation. Both wrapped states still report every action permission false. This demonstration is not an adapter, predictor, emitter, or trusted runtime arbiter; no shared stamp can be inferred from raw data.

The visual source replay retains actual envelope, sequence, token, roleless fixture, stage, clock and local contact predicates. It replaces native render with a mock socket model and samples no real seat, bone pose, geometry, world or actor. The seat clearance provider is an explicitly synthetic test input; it proves no collision. A stale frame can still echo the last accepted stage/sequence; a denied duplicate token on a new frame can advance **only the visual phase** in the source trace. Early, repeated, lower-token, cross-stage and unsafe swim/seat samples never promote any of those facts into a game action. Even a valid J3 water cue cannot replace J2 dry/wade or refused evidence.

The source suite verifies 3,017 assertions, including 140 visual frame projections, 186 raw-envelope holds, and 666 verdicts with every action bit false. Its 20 positive cases vary only a toy label, including local contact-bit combinations; they never execute a cue or scene. An identical explicit toy call is deterministic, and a supplied previous sample suppresses repeats/out-of-order values; there is no global journal, live packet authentication or producer freshness proof. Stock, profiles, saves, gameplay code, camera/controls, J3 files, engine, physical phone and APK were not changed or run.

```bash
set -e -o pipefail
sha256sum -c SHA256SUMS
python3 -IB verify_swim_visual_boundary.py | cmp - source-replay.json
python3 -IOB verify_swim_visual_boundary.py | cmp - source-replay.json
```
