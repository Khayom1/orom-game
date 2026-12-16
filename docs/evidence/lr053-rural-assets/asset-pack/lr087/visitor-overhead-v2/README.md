# LR-092 · fictional village visitor office · overhead and visual LOD v2

**Asset handoff only.** This directory adds a complete replacement placement contract, not a second collision layer. It is for the existing original, fictional public visitor asset only. No site, real facility, scene, gameplay, export or release is included.

## What to pair

Use the unchanged near and far GLBs from [the original public-office package](../public-office/) at `2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b` with **placement-v2.json in place of placement.json**. The older file is an immutable input, not a second shape set. Keep the same metre / +Y-up / +Z-front transform and unit scale for art, shapes and anchors. Bounds are local min/max; for each solid use center = (min + max) / 2 and full extent = max − min. Preserve the walkable ramp plane separately. The first 15 boxes, four anchors, entry and ramp are unchanged. The three additional fixed solids match the actual shared overhead components:

| Added box | Visual lower face (m) | Collision lower face (m) |
|---|---:|---:|
| Timber | 2.5300 | 2.5299 |
| Roof | 2.6590 | 2.6589 |
| Front fascia | 2.5400 | 2.5399 |

Each solid extends 0.1 mm outward on each of six faces to cover float-coordinate rounding. This is not a recommended engine contact margin. Keep all 18 boxes and the ramp present across LOD changes. Do not bake mesh collisions or simplify into one large slab. The unchanged far visual closes the aperture. Keep near while occupied, approached, crossing, visible or potentially visible in **any** view, including cameras and other actors. Unknown means near. Preload before exposure and abort any blend toward far if that state changes. Never expose the far mouth on an active entrance. If near cannot be provided safely, defer placement. The 22/32 m hysteresis band is only a trial distance when all overrides are false; profile it natively.

## Replay

Use Python 3.10+ standard library, no network or dependencies:

```sh
python3 -I -B verify_visitor.py
python3 -I -B verify_visitor.py --player-file ../../../../../../game/player.gd
python3 -I -B verify_visitor.py --emit /tmp/orom-visitor-v2-new-output
```

Run in this directory with the exact stock sibling present. The first command rebuilds both JSON files in memory and checks each byte. The second additionally checks the historical player blob; a mismatch requires fresh movement evidence before handoff. The third requires a **new** output directory. Input SHA-256s are in the replacement contract. The script checks six complete box faces on each LOD for every added solid, three walkable support quads, the far occluding face, and unchanged mesh/draw budgets (near 2,352 triangles / 17 primitives; far 580 / 11). No geometry, shader, material or texture bytes were added. Placement metadata grows from 4,067 to 6,070 bytes; the extra fixed boxes still require native profiling.

## Acceptance and limits

The player reference is [the pinned game/player.gd](https://github.com/Khayom1/orom-game/blob/2a20de7fbbd018ee6b892d8d11d541b3ed4b4d6b/game/player.gd): standing capsule height 1.74 m, radius 0.29 m, feet origin, launch speed 5.7 m/s and gravity 18 m/s². Starting at 0.24 m, the continuous free-flight top would reach 2.8825 m. The old proxies miss the overhead; all five vertical witness locations now meet the timber guard at 2.5299 m. First swept contacts at 30/60/120 Hz are modeled at ticks 4/7/14 respectively, counting launch as tick one. These use explicit free motion with gravity on following ticks, not observations of the engine or phone.

The ordered route goes from ramp toe to landing, through the opening, across the 1.5 m turn disk to the low public counter and back. The static test sweeps conservative upright cylinders over complete axis-aligned segments and checks triangle bounds as well as the fixed proxies. Support surfaces at or below deck level are handled separately. Tightest lateral clearance is 24 mm **beyond a 1.32 m-wide center probe**, not the player's own width; the approach to the counter has 70 mm spare beyond the capsule radius. The entrance header remains lower than the canopy. See `evidence.json` for individual measurements, rejected controls and 1,701 visual-policy cases. This is not an accessibility certification.

J1 still needs normal-input, off-center and moving jumps; slope, floor snap and step response; first/third-person spring arm; NPC access, camera and occupancy changes around LOD boundaries; native solver margins, cold-load behavior and handset costs. The static witnesses do not claim those passes. Revert by deferring this site and retaining the prior asset pins, not by enabling the collision-incomplete stock office.
