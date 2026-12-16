# LR-092 · general-shop canopy collision, v1

A separately installable collision contract for the **general store only**.
No mesh, roof dressing, terrain, door, input, jump, or player code changed.
Requires the pinned [stock general-shop shell](../shops/README.md) and
[accepted v2 door pairing](../general-hinge-v2/README.md). The grocery kit
does not use this shape.

## Native integrator contract for JARVIS 1

- Read [canopy-contract.json](canopy-contract.json). Add **one** static
  `ConvexPolygonShape3D` using its eight shop-local points; keep all 20
  existing fixed proxies and all six v2 moving leaf boxes. The shell (either
  LOD) and points use one identical shop-to-world rigid transform. The
  replacement neither rotates the shape a second time nor stretches it.
- The shape is the actual thin sloping canopy skin, shared by both LODs.
  It is about 8.14 × 1.443 m in X/Z and 62 mm thick vertically. Do not use a
  filled vertical-volume box, an infinite ceiling, a coarse AABB, or a second
  copy tied to the other LOD. Small raised decorative roof ribs stay cosmetic;
  this is not a new climbable roof or new ground/navigation footprint.
- Keep normal jump input and let existing collision resolve head contact.
  Configure the shop's existing static collision layer and test all intended
  actors; do not change global jump velocity or add an invisible wall or
  navigation barrier across the approach. Disable this single addition for
  rollback, independently of the accepted hinge.
- Native acceptance is still required. Walk through in both directions with
  the accepted opened leaf; jump from the central landing and verify a real
  underside hit followed by landing; jump on the clear ramp and confirm
  unaffected jump height. Test both LODs without shape duplication, the
  existing door swing, player/NPC/camera behavior, actor collision masks and
  whether the approach still works at the actual placed site. There is no
  game, device, FPS, APK, or release result in this package.

## Static evidence and replay

The verifier decodes the pinned GLB position/index buffers. In both LODs it
finds exactly eight identical corners and twelve identical outward-facing
triangles forming one closed sloped prism. It compares the complete six-face
mesh to the emitted same-point convex hull. Six negative controls reject a
flat AABB, missing/duplicated points, a 1 mm misplaced corner, duplicate
colliders and an extra local offset.

| Witness | Result |
| --- | ---: |
| Lowest new obstacle vs upright walking capsule over 0.12 m support | **623 mm vertical clearance** |
| Lowest new obstacle vs highest part of the v2 swinging leaf | **221 mm vertical clearance**, throughout the swing |
| Underside at landing center X=1.69, Z=3.90 | **2.534351 m** |
| Unobstructed capsule-top jump apex with stock dynamics | **2.810 m** |
| Modeled rising capsule and exact sloping underside | **clear on tick 8, crosses on tick 9** |
| Finite canopy extent vs capsule at ramp control Z=5.15 | **0.580 m horizontal separation** |

The jump witness uses a 0.29 m radius / 1.74 m upright capsule, 5.7 m/s dry
impulse, 18 m/s² gravity and 60 physics ticks/s from [the pinned player
source](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/game/player.gd)
and [project settings](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/project.godot).
For the exact continuous upward capsule support point on the sloped plane,
the idealized contact is at tick 8.940 from takeoff, not an engine reading.
The stock fixed proxies leave at least 0.810 m of space from the complete
vertical center jump, except the intentional landing/foundation support.
The test does not simulate native swept-body contact response or camera.

From this folder with pinned sibling asset folders:

```sh
python3 -I -B verify_canopy.py
# Optional: additionally verify the two raw motion source Git blobs.
python3 -I -B verify_canopy.py --motion-root /path/to/pinned/game/checkout
```

Use `--shops` and `--hinge` if the pinned inputs are kept elsewhere.
The optional motion root must contain `game/player.gd` and `project.godot`.
The script is read-only; `--emit contract` and `--emit evidence` print
reproducible files. See [static-evidence.json](static-evidence.json).
