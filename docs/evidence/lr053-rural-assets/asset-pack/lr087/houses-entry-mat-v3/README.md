# LR-093/094 · Ду ҳуҷра / optional detached-room mat layout

A single optional art change to the
[reviewed entry variant](https://github.com/Khayom1/orom-game/tree/e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-entry-index-v2).
The red mat and its two cream stripes shift **0.26 m along local −Z**
in the detached room only. No change to the room, main-house mat,
furniture, route, door, ramp, other compound, catalogue, or game code.

![Left: previous mat under the modeled foot envelope. Right: alternate placement clear of the same endpoint.](planview.webp)

CPU plan view of the two pinned meshes. Roof, lintel and doorway header
hidden for inspection, flat vertex colors, same camera scale and open
door. Dashed lines mark the centered 0.64 m route near its end. The
ring marks the 0.29 m reference radius in plan. Labels report the signed
**3D** capsule gap to the mat, not the projected ring distance, a measured
game collision or a device result.

## What the change resolves

On the final flat leg of the annotated detached route the existing
reference capsule can visually overlap this low mat. The room endpoint is
X=−4.19, Z=−1.05, foot Y=0 m. Against each closed cuboid, the calculation
uses the exact minimum distance to the swept vertical center segment at
Y=0.29…1.45 m, less the 0.29 m radius. The final leg is axial, so those
segments sweep a rectangle. This is **not** an assertion that a decorative
mat obstructed the player in the game.

| Signed modeled gap | Prior | Alternate |
| --- | ---: | ---: |
| Mat base | −36.852 mm | +144.608 mm |
| Near stripe | −19.037 mm | +188.979 mm |
| Far stripe | +744.130 mm | +816.989 mm |

The new base has a nominal 50 mm lateral margin to the square route
witness. The nearest nonfloor fixed proxy is about 240 mm away. The mat
group clears the full conservative door-leaf disk by 511 mm. Its padded
5 mm envelope meets no unrelated mesh triangles. The pre-existing mat
height, including its 15 mm base offset above the floor, is unchanged.

[Static evidence](mat-evidence-v3.json) also tests all **nine** axial
segments of the original detached route using a continuous swept square
(±0.32 m in X and Z, Y=0.002…1.90 m). The previous near intersected 16
mat/stripe triangles on the last leg. The alternate near, exact original
far and fixed boxes have no intersections in that prism. This deliberately
excludes ground-level details, including the yard pavers, ramp height,
surrounding terrain, seam behavior and underfoot support. It is not a
native traversal test or whole-house clearance approval.

## Exact selection, not an in-place patch

Use the [Du-only selector](mat-contract-v3.json) instead of overwriting
any v2 file. The displacement is baked into this one near GLB. **Do not**
move the compound node or apply the displacement again.

* One active tier: this near **or** the exact original [Du far](../houses/du_hujra_far.glb),
  never the v1 indexed far. Keep near before approach, interaction,
  uncertain visibility or occupancy. The far art has no such mat.
* Keep the [threshold kit](https://github.com/Khayom1/orom-game/tree/f737c298592d4a77d4ff2b44c18de1a3699f26aa/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1)
  ramp mesh once, both exact hulls, and both direction overlays including
  detached inward −X. Paths for these entries resolve at that kit. Use
  all original fixed proxies plus the 32 exact overhead boxes once; the
  selector rebinds the unchanged triangle IDs to this new near digest.
* Reject missing/mismatched dependencies. To roll back only this layout,
  restore the complete pinned v2 configuration with its own selector,
  visual caveat and native holds. Defer the site if no separately approved
  world baseline exists. Never reopen an obstructed stock entrance.
* J1 still owns site selection and native import, support, path, moving
  leaves, NPCs, camera, collision margins, LOD and device checks. No
  game run, APK or claim of performance improvement here.

## Reproduce

From this directory, with the full sibling sources at
[e8ee2e0](https://github.com/Khayom1/orom-game/commit/e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea)
and the threshold kit in a separate checkout:

```sh
TH=/path/to/f737c298/docs/evidence/lr053-rural-assets/asset-pack/lr087/houses-threshold-v1
python3 -I -B mat_shift.py --threshold-root "$TH"
# Optional extra source pin and fresh output in an absent directory:
python3 -I -B mat_shift.py --threshold-root "$TH" --motion-root /path/to/1cefb799 --output /tmp/orom-du-mat
# Only in a fresh, isolated Blender background process:
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python mat_shift.py -- --threshold-root "$TH" --blender
blender --background --factory-startup --disable-autoexec --threads 1 --python-exit-code 1 --python planview.py -- "$PWD" "$TH" /tmp/orom-du-plan.webp
```

Python 3.10+ stdlib; 19 refusal controls. The isolated Blender 4.3.2
comparison sees the same transforms, colors and 4,427 records, 2,040
triangles, four primitives and 139,820 GLB bytes. Only 84 position Z
fields change (108 expanded corners, three 12-triangle cuboids starting
at 982, 994 and 1006). All binary normals, colors and indices are exact.
In Blender the largest change from the intended translation is
1.10 × 10⁻⁷ m and the imported normal component difference is at most
5.96 × 10⁻⁸ on the mat only. Plan-view raster bytes may vary by renderer.
Original and derivative art retain [CC0-1.0](../houses/LICENSE.txt).
