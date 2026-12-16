# LR-113-A · independent detached swim/visual boundary review

**Scoped source proof passes; any producer join, native state, or action remains HOLD.** No J2 producer, J3/J4 UI or prototype, stock, donor, engine, CI, APK, or device data was modified or run.

The [LR-123 C5 commit](https://github.com/Khayom1/orom-game/commit/603fa29c489ac322b9cd8bd7e84c32725943a54d) five nominated source/readback/receipt artifacts were directly read at the exact ref and rehashed: 19,441 bytes, each separately matching its complete added-file diff, Git blob SHA1, and SHA256. The earlier published native receipt is historical provenance only; no native verification was attempted. The exact unchanged J2 v1.1 source is 4f8e51cb64d04bb7a5f957bac0de8649d50a6b32adb370bc10a1086a266a3766.

**Different authorities and clocks:** J2 has recipient, world, role, epoch, and a strictly contiguous gameplay tick plus authored world-water membership and bed. J3's producer input has a host-set fixture/revision, local geometry sequence, delta and command token with strictly increasing frame sequence that may gap. Its 15-field readback exposes last accepted sequence, stage, status, fault, seen token, fixture, phase and local contacts; no revision readback or J2 world/role/actor stamp exists. A stale visual request can echo the same accepted sequence, stage, contacts and phase; a duplicate command token on a new valid frame can advance only the local visual phase. Neither is permission to touch the game.

Both isolated Python modes replay the exact original receipt and the independent 185 probes identically: 175 HOLD, 10 fixed information-only labels, and nine false action flags on every result. This includes both local roles, deliberate collision in visual fixture/revision numbers across the toys, strict gameplay depth/immersion boundaries, old-tick replay, accepted readback echo, token denial, and 48 mixed seat-contact shapes each in both toy and raw checks. Actual model frames with invalid occupancy were denied by C5; a manually falsified ignored occupancy or socket field in a well-shaped toy can still output the fixed text, never a permission, because this disconnected toy is not the whole C5 validator. An uninitialized Python record fabricated outside the supported typed harness is not a valid input protocol; the raw refusal does not read it. There is no registry, render, sink, active connector or authenticated clock. Fixed text `toy_swim_pose_agrees` is not a command or cue emitter.

~~~sh
set -euo pipefail
sha256sum -c SHA256SUMS
for flags in -IB -IOB; do
  python3 "$flags" review_swim_visual.py | cmp - independent-swim-visual-result.json
done
~~~

