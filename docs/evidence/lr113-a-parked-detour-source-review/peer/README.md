# LR-006 / LR-113 A · independent parked-detour current-prefix review

**Bounded portable current-prefix custody corroborated; native, route-wide safety and integration HOLD.** Exact author replay (31 source, 122 directed, 1,728 portable matrix checks) matched in both isolated Python modes. This peer independently rehashed public #90 commit/tree and 17 stock source/archive blobs and added **68 named controls**. The preserved before-fix trace ends with Kamol switching goals and swimming; the documented later 31 Linux checks are historical. The new cases do not show a current player or NPC frozen beside a vehicle.

## New independent evidence

- In an isolated fixture, the first waypoint starts .30 m away and the pose advances only .035 m, putting the waypoint inside the old .28 m pop tolerance while **remaining well inside** the candidate's new .055 m origin limit. A same-goal intact route passes, but a popped list is held with zero recheck queries; the equivalent terminal pop after 23 checks is also held. The exact source captures the weak actor identity, simulation owner, SceneTree, World3D and body RID and rechecks those with route values, frame and origin before its only candidate route write.
- A small new box on a previously clear middle edge stops the model's raised sweep; a low box on the final local edge stops the full-body approximation. A budget-short attempt does not let the next cut bypass a changed edge. A positive current original-front result keeps the old route; without it and with no complete detour, the steering decision stays in the waiting branch. The original movement loop brakes gradually via velocity, not a forced position freeze.
- The positive local prefix preserves the entire original suffix exactly, without verifying that tail. A moved obstacle can block that tail while the local prefix still passes. An eventual solver/steering pass, not this receipt, owns later motion and obstacle decisions.

## Separate limits of the Python projection

The dry model overstates exact source agreement in two ways. It demands identical destination tuples, whereas the exact source keeps the original strict squared distance test below .0001 (inside 1 cm, not at 1 cm), plus state and route values. It does not bind a semantic goal ID. The dry model also requires the rejoin XYZ to equal the old route point. The GDScript retains the rejoin XZ while resampling Y from ground: the model refuses the synthetic 34.02→34.00 m rejoin, while the source shape deliberately allows that transformation before checking current support and preserving the suffix. Neither fact indicates an observed production actor state.

The synthetic input takes an untyped Python budget: 22.25, NaN and infinity can return the 23-query proposal, a Boolean acts like an integer, and text/null can raise a TypeError. These are out-of-domain model behaviors, not malformed GDScript inputs or authorization; the source reserves fixed positive integer query counts against a shared 48-query cap. Higher per-segment body-slide work can make a complete same-frame proof exceed the cap and therefore continue to wait; no progress/latency or phone performance claim is made. Foot points, blocker footprints and budget here are inert test values.

~~~sh
set -e -o pipefail
for flags in -IB -IOB; do
  (cd "$FROZEN_AUTHOR"; python3 "$flags" verify_detour_source.py | cmp - source-replay.json)
  python3 "$flags" "$PEER/review_parked_detour.py" --author "$FROZEN_AUTHOR" --stock-git "$EXACT_90_BARE" \
    | cmp - "$PEER/independent-replay.json"
done
~~~

This peer does not mount a scene, move a body, alter a route in the game, modify stock/other work, or run Godot, CI, an APK or a device.

