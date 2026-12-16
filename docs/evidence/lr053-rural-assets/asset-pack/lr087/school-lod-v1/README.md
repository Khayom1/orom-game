# LR-097 · МАКТАБ · scene-independent school LOD contract

This source-only overlay is for the exact [original school visuals](../school)
at **fa4ccb34** and [accepted single fixed-proxy/route set](../school-route-v1)
at **8c710e18**. No new mesh, colliders, camera code, world placement,
forecourt result, device measurement or build. The already accepted
13-segment centered body route is not redefined or re-tested here.

## Why distance alone is unsafe

- In the decoded near assets the classifier found **12 desk tops, 12
  benches and both parked leaves**; the far omits all of them. Two
  mirrored oblique gallery-eye tests see an actual desktop through
  both faces of the open front aperture at a screen edge, while the
  center ray hits opaque facade glazing. The actual target is
  missing in far. Stock opaque glazing remained opaque at all ten
  sampled front/side spots; that is not a general occlusion proof.
- A source-space pinhole example has the near AABB only **84.6036
  projected pixels wide** in a notional 1280×720 viewport, yet its
  central ray still sees the near chalkboard area. The same target
  disappears in far. These are not real in-game camera settings
  or measurements. They invalidate width alone as a semantic gate.
- Both ±1.15 m shoulder-point sweeps, out and back at Y=1.58 m,
  hit the actual near parked leaf and miss the corresponding far
  visual. **The same fixed leaf proxies still cross the rays**
  in either visual tier. These point probes are deliberately
  outside the accepted player-center strip. This is evidence of a
  visual/visibility mismatch, not a demonstrated native collision
  fault or an admissible off-axis gameplay route.

## Contract for JARVIS 1

Use [school-lod-contract.json](school-lod-contract.json). Keep one
locked, 23-shape collision/proxy set and actual occupancy, actor,
furniture and interaction state outside the visual swap. Leave the
parked leaves static, as authored; they are not an animated door
contract. Portal and padded-leaf AABBs are conservative visibility
guards **only**, not collision or runtime occluders.

Keep near if an actor is present, an interaction or arrival is pending,
a relevant camera can see the near-only room/leaf surfaces, a camera
is entering/exiting or a swept shoulder/secondary view could intersect
the protected zone, or anything about those facts is unknown.
Consider **all** frusta and previous/anticipated poses, not just the
dominant center ray. The same hold applies if the parked state or
exact materials/occlusion cannot be verified. Defer new activations
or retain the last proven near if near is unavailable; do not use far
to hide an occupied or uncertain instance.

Far demotion is **not enabled by this package**. A later reviewed native
trial may use below 100 pixels / restore at 130 pixels with positive
full-view exclusion, near-residency lead time and a complete quiet
window with enough forecast time to load near again; a prior FAR also falls back immediately when that proof is lost. Those are trial values, not device FPS, latency or guarantees.
A newly exposed view immediately requires near, regardless of width.
Never disable a collision, change a proxy/pose, drop occupancy or
teleport an actor at LOD switch. Confirm native oblique visibility,
camera cuts, exit/return, actor/seat state, stream delay/uncertainty,
exact proxy continuity, forecourt conditions separately, and actual
handset timings before any runtime adoption.

## Offline replay

The verifier decodes actual triangle/GLB positions and node offsets,
replays two oblique rays, the below-threshold center view, opaque-window
controls and both directional shoulder segments. It evaluates **131,220**
tri-state, history, availability and width cases plus nine explicit
handoffs and malformed values. [Exact evidence](school-lod-evidence.json).
No unsupported GO/ready verdict is produced.

Python 3.10+ standard library, from this folder beside the pinned inputs:

```sh
python3 -I -B verify_school_lod.py
# Or pass explicit pinned input folders:
python3 -I -B verify_school_lod.py --stock /path/school --route /path/school-route-v1
```

For clean reproducible output, pass `--emit` with a new directory outside
the source inputs. No Godot, web, PR, CI, APK or protected merge here.
