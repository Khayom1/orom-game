# LR-049 · Preserve player access while both new homes are inhabited

On the exact combined [PR #52](https://github.com/Khayom1/orom-game/pull/52) head `a95396c39ce2e77a213e4ae7eb19917eaebd4d33`, the original Main housing fixture could enter the first house and sleeping alcove but could not return to the normal seating route. The first run had an outer timeout; the second retained the original inputs and assertions and attached a read-only listener. It recorded at least 720 slide contacts while W was held with real production resident `p021_n01`. At 180, 360 and 720 contacts both velocities were exactly zero at a 0.564796805 m separation. The failed goal was local `(0, 0, .06)`, the common entrance/bench/bed crossing. No test shortcut, artificial placement after the old road entry, actor disabling, or collision layer change was introduced.

The only production edit moves the hall-lane route to the wall side inside both homes, at `x = sign(entry_x) * 3.25 m`, `y = .066 m`, and local z values `-3.14, -2.53, -2.13 m`. This strip has at least 1.80 m centerline clearance to the original entrance, room and seat verification paths (1.23 m beyond the conservative sum of the standing capsule radii). Nearest authored cabinet point is approximately .562 m away, the front-wall inside face .77 m, outer-wall inside face 1.04 m, each exceeding the .28 m widest resident capsule. Those are bounds on current authored geometry, not a substitute for native play. The porch lane, original routes, physical walls, doorway, seats, roofs, identities, spawn/support checks and four-offline-body cap are untouched.

## Reproduce

On the exact source with the reviewed Godot 4.6.3 Linux build, prepared assets and exact inherited settlement bakes:

```sh
godot --headless --fixed-fps 60 --path . --script res://qa/bogiston_infill_test.gd
godot --headless --fixed-fps 60 --path . --script res://qa/infill_household_activation_test.gd
godot --headless --fixed-fps 60 --path . --script res://qa/bogiston_pilot_clearance_observer.gd
```

The observer inherits the original housing fixture and records existing contact on its physics-frame signal; it does not move player or residents, intercept input, alter original assertions or skip a failure. Scope is Linux headless and draft-only; proof for the follow-up exact head is recorded separately on the PR once both original fixtures exit successfully. No real-LAN, physical-device or release claim.

### Preserved reproduction receipt

The first original fixture trial was capped at 56 seconds after 7 named checks passed. In the longer original-fixture run with the committed passive observer, the helper recorded these same coordinates and then returned **exit 1 / 12 of 15 executed assertions passed**. The first bench and exit were blocked; the second-home entry assertion then started from the trapped first house. That third failure does not establish a separate defect at the second house. Original save identities and uninterrupted physical steps were still verified. Native raw SHA-256: `85172a886c34d68428ea13bb4a495104bb24941d4766b0b3bc8bc28b25d54f36`. Observer SHA-256: `72d37cfb6770734be826c6ab36b73e153a0e73b0bb0df84d131508f498f8d39b`.
