# Panj hospital approach: parked Opel versus working pedestrian

The white ҚАБУЛГОҲ sign, green ECG strips, and ramp geometry match the
hospital model. This is a reconstruction of the screenshot, not a recovered
device save. The same orderly is materialized through the stock Solo menu
and goes on his scheduled shopping break. No actor is teleported or driven
by the test. The camera/player are placed nearby and the original fleet
Opel is parked in one of two deliberately disclosed positions.

* **Stock, after sale:** Opel centered at hospital-local (0.4, 9.03) XZ.
  The intermediate return marker (0, 8.55), but not his actual duty post
  (-0.82, 11.75), was under the car. Retrying the identical forbidden
  destination left him 2.95 m away for over 127 simulated seconds.
* **Stock, car already parked on departure:** neither a trip with that
  same blocked connector nor one with an Opel eight metres along the walk
  completed in 15,500 frames. In the latter the goal was beyond the old
  bounded planner's horizon.
* **Changed:** if a real parked body covers a transit marker right in
  front of the stopped shopper, continue to the next leg rather than
  insist on visiting the exact coordinates. The destination is not
  considered reached without physically walking there. A blocked
  workplace can use another real post at the same site, not a vacant
  point on the road. Civic staff can temporarily rejoin a long leg at a
  validated, reachable intermediate point. Sampling, hull checks, slope
  checks, body collision and the existing per-frame query ceiling remain.
  Alternate local routes avoid the Panj driving lanes except at the
  existing pedestrian crossings; at the central fork there is room to
  walk past a vehicle already yielding there.

Native Godot 4.6.3, installed code30 resource payload with candidate
scripts overlaid, stock Solo title. Three runs (shopper.gd): default,
`--outward`, and `--outward --long-leg`. The initial shopper and the parked
Opel stayed the same instances, the shopper bought and returned under his
own AI, and the car remained unmoved. Continuous normal motion, no rescue
warp/collision disabling. The result is for the regular district market
staff, not a claim that every pedestrian AI or a physical Galaxy was
tested. Test support is not shipped in the APK.
