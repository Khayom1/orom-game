# LR-101 · Static orchard hurdle and courtyard gate collision

An opt-in, source-only successor to the two **LR-065 timber** visual
pairs in accepted [#64 at bdf0be4a](https://github.com/Khayom1/orom-game/tree/bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c/assets/rural/reference_pack_lr053/lr061/timber).
The frozen visual GLBs, textures/materials, shadows, placements and
original inventory are unchanged. The old sizes are optional art hints,
not deployed game colliders. This package does not diagnose a live
engine defect, a real farm structure, or a functional gate.

## Source defect and correction

| Static prop | Old hint: side-sweep clear | Actual rendered mesh in the same capsule | Replacement |
| --- | ---: | ---: | --- |
| Orchard hurdle | 30 mm | Near and far rail points are **54.98 mm inside** the capsule | 8 post/binding boxes, 4 sectioned rail boxes |
| Courtyard gate panel | 21 mm | Near ironwork **22.00 mm inside**, far hinge strap **11.00 mm inside** | 9 slat boxes, 2 crossbar/joinery boxes, 1 oriented brace, 1 latch |

Each example uses a stationary-height **0.29 m radius, 1.74 m** upright
capsule swept laterally beyond the old suggested X extent, on an
idealized local ground plane. Both decoded LODs reproduce the old
proxy false-clear witness. The new shared compound contains every
assigned real triangle in both visual tiers; the split rails are
clipped before coverage checks, including triangles crossing the
join. A real clearance probe wider off each end remains clear.
Line rays distinguish rail/slat openings and the gate arch from an
oversized solid slab. Open diagnostic rays are **not walkable passages**.

Near-only hurdle bindings and gate hinge barrels also have actual
near hits with far misses. Holding near around an occupied or visible
approach avoids leaving an invisible detail collider at a contact.
There is no change to mesh or shadow rendering, no measured runtime cost,
and no lower collision count claim compared with an inaccurate one-box hint.

## Integration contract for JARVIS 1

Use [rural-boundary-contract.json](rural-boundary-contract.json) only as
an opt-in static **replacement** for the optional old whole-prop box,
never in addition to it. Copy one fixed compound of 12 or 13
BoxShape-style pieces, with local `center_m`, `half_extents_m`,
and basis **column** vectors per box (the diagonal gate brace is
oriented). Apply the same one rigid transform as the exact paired visual
asset. Do not apply a second local transform, nonuniform scaling,
or stock proxies from another asset. Preserve the same compound and
owner state when the visual tier changes. Do not treat a loose gate
as an operated door or the hurdle as a climbing surface.

AABB trigger regions are diagnostic, not collision shapes or a latency
guarantee. Default to near, or defer new activation/retain the last
proved near when unavailable. Only a separately approved native trial
may consider far after verified absence of contact, visibility and
approach in all relevant views, a valid matched pair, and a complete
quiet window with enough future near re-admission lead time. Missing
or uncertain state is never a far permission. Do not remove actors
or physics on swap. Rollback means defer the site or restore its last
separately approved world scene; do not enable the undersized art hint
as an interim collider.

J1 still owns place, underlying terrain, character/vehicle and camera
sweeps, occupied/adjacent route checks, revolved scene transforms,
native preload/LOD continuity and mobile cost. No live game, workflow,
APK, APK-triggering CI, signing, protected merge or release.

## Reproduce

Python 3.10+ standard library. Point to a local copy of the pinned
LR-065 `timber` directory, including its original `inventory.json`:

```sh
python3 -I -B verify_rural_boundaries.py --timber /path/to/pinned/timber
```

Pass `--emit /path/to/a/fresh/directory` to regenerate the exact
json files without writing to stock. See [rural-boundary-evidence.json](rural-boundary-evidence.json)
for exact immutable input hashes, triangles, capsule witness, shape
coverage, 1,944 policy combinations and negative checks.
