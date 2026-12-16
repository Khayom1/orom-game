# LR-092 · ХӮРОКВОРӢ · grocery canopy collision v1

Additive collision for the **grocery** in the accepted [corrected grocery-door
package](https://github.com/Khayom1/orom-game/tree/f21a40f2d8a8445ab4b461e7dab7401870dd663a/docs/evidence/lr053-rural-assets/asset-pack/lr087/grocery-door-v2),
commit `f21a40f2d8a8445ab4b461e7dab7401870dd663a`. The existing
corrected shells, door leaf, pivot, threshold, ramp, path and all original
colliders remain untouched. This contract is not for the wider general shop.

## Install under JARVIS 1's site and actor scope

- Read [grocery-canopy-contract.json](grocery-canopy-contract.json). Add
  exactly **one** static `ConvexPolygonShape3D` from its eight original
  shell-local points. Use a rigid world transform identical to the corrected
  shell. Do not rotate the points separately, change their scale or use both
  a far-LOD and a near-LOD copy. Keep all **19** fixed shell collision boxes
  and all six accepted moving leaf boxes, with the paired pivot.
- The hull is the complete shared sloped canopy skin. X extends from −3.380
  to +0.460 m, Z from 2.337 to 3.490 m. The approximately 62 mm vertical
  thickness, underside, weather-facing surface and end caps follow the
  actual binary mesh. Decorative raised ribs are not separate colliders.
  Do not use a flat oversized box, a filled entrance, a roof-sized
  navigation blocker, or an infinite ceiling.
- Use the existing shop collision policy; leave jump input and movement
  unchanged. A correctly installed ceiling stops only geometrically
  intersecting movement. Roll back by removing only the new hull, not
  changing the independently accepted door or reopening its closed route.
- JARVIS 1 still must verify real bidirectional walking, inside turn,
  ordinary jump under the canopy, unobstructed jump at the ramp control,
  collision while the door moves, LOD swap with one shape, camera/actors,
  native collision settings and placement at the actual site. This is
  not a native integration or APK result.

## Static acceptance

| Witness | Result |
| --- | ---: |
| Near/far canopy parity | Same eight binary corners and all 12 outward-facing, watertight triangles |
| Lowest canopy vs walking capsule above 0.120 m support | **493 mm vertical clearance** |
| Canopy vs all parts of v2 rotating leaf | **91 mm minimum vertical gap** |
| Underside at landing X = −1.450, Z = 3.050 | **2.426950 m** |
| Unobstructed stock capsule-top jump apex over this landing | **2.810 m** |
| Idealized upward stock capsule at the new underside | Clear on tick 7, penetrates on tick 8 if unclipped; analytic crossing **7.048** |
| Off-canopy ramp jump control at Z = 4.650 | **870 mm** horizontal separation from the canopy, including capsule radius |

Both shell files and the paired leaf/contract are pinned by exact SHA-256 and
Git blob ID. The source proof rejects seven malformed cases: oversized flat
AABB, lost corner, duplicate corner, 1 mm corner drift, duplicate shape,
unintended local transform, and an LOD with a missing canopy triangle.
The motion constants are verified optionally from the complete pinned
[stock player](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/game/player.gd)
and [configuration](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/project.godot).
The current 17 non-support boxes stay at least 0.460 m from the full upward
capsule; the landing/foundation are intentional supports. The models do not
claim actual physics solver contact, device behavior, or test completion.

From this folder, with the pinned `grocery-door-v2` sibling:

```sh
python3 -I -B verify_grocery_canopy.py
# Optional native-source provenance check (reads source files, does not run Godot):
python3 -I -B verify_grocery_canopy.py --motion-root /path/to/pinned/source
```

Use `--door-package PATH` to point to an alternate local copy of the pinned
door package. The verifier is read-only; `--emit contract` and
`--emit evidence` replay the files via standard output. See
[static-evidence.json](static-evidence.json).
