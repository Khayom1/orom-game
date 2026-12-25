# Playable cabin fit: actual lower-body and steering geometry

The stock player uses the original Rocketbox seated clip and a tilted
whole-character seat transform. That solved roof clearance but rotated feet
below the actual floor on the six rear seats, and through the front footwells.
The production private fleet registers four occupants each in the Opel Astra G,
Toyota Corolla S 2012, BMW M5 CS (driver and three passengers). There is no active
middle seat; this patch neither invents one nor changes seat counts or LAN slots.

The original skinned model, limb proportions and visible upper mesh are retained.
Chassis-local measured footwell contacts provide a two-link anatomical lower-body
pose that inherits every chassis transform. No limbs are hidden, removed or scaled.
The original Astra/Corolla torso frames and hand IK stay unchanged; the BMW driver
only has a measured 0.12 m rear / 0.025 m lower cushion fit, validated against its
actual 65-angle steering-rim checks. Passengers and authenticated LAN occupants
use the actual reserved seat. Other character animations and traffic-specific
NPC systems are opt-in independently; on-foot exit clears the cabin contact.

## Native evidence on Godot 4.6.3

CPU skin deformation of the actual imported vertices and all original displayed
near-cabin mesh triangles, compared in chassis space, 18 matched vehicle/seat/steering
poses (all 12 active seats, three front wheel positions each). Actual low native
shell-plane and lateral ray intersections at each of 7,218 shoe vertex samples:

- 6,820 shoe samples below the cabin floor before, zero after.
- Worst measured floor clearance: −556.31 mm before; +27.06 mm after.
- No missing floor/side rays and no shoe sample outside the side envelope after;
  minimum side clearance +228.55 mm.
- Lower-limb/car triangle crossings 3,178 → 363; shoe triangle crossings 1,947 → 21.
  The remaining intersections are interior upholstery/trim contacts (seven Corolla
  driver shoe/trim triangles per sampled steering pose), **not** exterior shoe
  breaches. This is not a claim of collision-free upholstery or a photorealistic
  complete physical cabin reconstruction.
- Native original rotating steering rim vs lower limbs: 195/195 checks; no triangle
  crossings. Original skinned hand/rim sweep 198/198. Original cabin/roof/high-speed
  tilt and dynamic 67 m/s rollover attachment 121/121. Production gear controls
  69/69; current selector-aware native seats 101/101.
- Matched native BMW showroom render (1280×720, scale 1.0, real imported near art,
  no cutaway, no geometry hiding), rear occupant shoes protrude visibly below the
  previous body, absent after while the full same player is retained. Native stock
  driver-lens render shows windscreen clearance and palms on steering wheel. These
  diagnostic images were captured on Mesa software GL Compatibility, not a run
  on a physical Galaxy A35 and not mobile performance evidence.

## Reproduce

Use the pinned original hydrated player and actual Godot-imported source:

```
mkdir -p playable-seat-proof/after
OROM_SEAT_DUMP="$PWD/playable-seat-proof/after" godot --headless --path . --script res://qa/playable_cabin_geometry_dump.gd
python qa/playable_cabin_geometry_check.py after
godot --headless --fixed-fps 60 --path . --script res://qa/district_leg_wheel_surface.gd
godot --headless --fixed-fps 60 --path . --script res://qa/district_grip_surface.gd
godot --headless --fixed-fps 60 --path . --script res://qa/cabin_attachment_geometry.gd
godot --headless --fixed-fps 60 --path . --script res://qa/code37_driver_ranges.gd
```

The dump writes real float32 vertex/triangle coordinates and JSON metadata into
the explicitly chosen diagnostic directory; the Python reader compares actual
ray/hit intersections, not collider AABBs or bone-only heuristics. It uses NumPy,
which the repository's existing CI already installs. Compare to a separately
checked-out original baseline using a second diagnostic directory. The matched
visual evidence and exact logs are separately retained with the review receipt.
The Android resource list and actual package identity were not changed. No new
APK built or physical device test inferred from this source-only patch.
