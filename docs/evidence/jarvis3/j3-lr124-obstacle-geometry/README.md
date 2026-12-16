# LR-124 · detached obstacle-prefix geometry verifier

**Synthetic native geometry only.** This small Godot project builds its own slab, parked box, low terminal obstruction, tail blocker and stationary capsule probe. No previous observer or route code is copied, imported, executed or mounted; no real NPC, actor, path planner, controller, terrain, world, vehicle mechanism, saved state, device or profile is used. It does not decide or grant passing, detours, restarting, movement, or route writes.

The read-only context is the [released packet] and peer pinned in [input-pins.json](input-pins.json): 9d369703f3d58b07faffb676d8957fa6b899dadf, tree 66be7b940bceada2567123cd64c435919b6fa546; J2 source SHA-256 69f2f051394b375deef6b963b8a8ed84865eddedb7de28edca2b850571cf845f, independent receipt SHA-256 37c42a4bfe14f3c9de5dcc0f8b88f3311531c1b88efd81fba06a64510ce6f837. The earlier author/peer **portable** checks remain distinct. This repository lane's exact reciprocal acceptance a58a9f80917050b6cda9dce8d2f3796e93232d90 covers only the detached verification. J2 still owns the actual actor, route, blocked/retry behavior, and deployment decision.

[released packet]: https://github.com/Khayom1/orom-game/tree/9d369703f3d58b07faffb676d8957fa6b899dadf/docs/evidence/lr113-a-parked-detour-source-review

## What the new engine checks showed

| Native isolated control | Observed discriminator |
| --- | --- |
| Straight line vs parked proxy | Both raised cast and independently queried full body stop at fraction **0.1152**. The latter resolves the actual synthetic parked box as collider, without moving the probe. |
| Three-leg bypass | The **8.702 m** prefix issues **17** accepted sampled supports, three initial-overlap checks, three raised capsule casts and three full-body casts. All legs report clear geometric observations for those exact inputs. |
| Same context, new low terminal block | The next engine tick retains the same world, floor, probe, parked box and blocker RIDs and exact probe pose. Moving the synthetic **80 mm** block into the last leg retains a clear raised cast (fraction **1.0**) but the full body stops at **0.2090**, with a checked blocker identity. The prefix is held. |
| Unswept suffix | An actual blocked tail (separately measured fraction **0.3438**, actual tail collider) leaves the short prefix observation unchanged. Requesting whole-tail acceptance is held with **zero** queries. The independent tail counterexample is not counted as prefix coverage. |
| Bounded work | **25** queries leave one full-body leg unobserved and hold. A new frame reruns the local cut and detects the new blocker. In one busy frame the successful 26-call observation plus the second 22-call incomplete cut reaches **48**; no inherited progress. |
| Invalid geometry or phase | Oversized cardinality, distance, displaced origin, invalid budget and pre-signal requests make zero calls; a 60 mm support-height mismatch, an actual wrong support RID, absence of support, and starting overlap are refused. Godot's physics-frame flag was already true in setup; the fixture only opens its read window after its own signal. The marker has no power to attest an arbitrary production phase. |

See the [evidence diagram](geometry.svg) for the parked box, moved low block and unchecked suffix. It is a vector schematic generated from the measured fixture's recorded coordinates and results, **not** a Godot screenshot or live map. Distances and safe fractions are receipt values rounded for display.

The three-leg positive includes distinct raised and body cuts and a start overlap check, not a full body steering simulation. The raised capsule is 1.58 m tall, 0.30 m radius, with 0.90 m center height; the full probe body is centered at 0.79 m. The obstruction casts filter separately from support. Toy-specific range and <=8-segment/24-support-point gates bound query calls. The native direct-space and body-test APIs are called, but the fixture does not implement floor-slide recovery, vehicle movement dynamics, sampling between supports, water grade/provenance, or the source's A* and route custody logic. Sampled supports alone are not continuous-ground proof. The call cap measures script-issued native queries, not internal solver operations, complexity, time, FPS, or mobile performance.

## Verify

Use Python 3.11+, the exact local read-only Git object directory, and the official [Godot 4.6.3 Linux x86-64 executable](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable), build 4.6.3.stable.official.7d41c59c4, SHA-256 f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3. Each engine process uses only three new fixture files copied byte-for-byte into a temporary project with isolated user directories.

    P=prototypes/jarvis3/j3-lr124-obstacle-geometry
    T=tests/jarvis3/j3-lr124-obstacle-geometry
    python -B "$T/replay.py" --git-dir "$EXACT_LOCAL_GIT" --godot "$GODOT"
    python -B -m unittest discover -s "$T" -p 'test_*.py' -v
    python -BO -m unittest discover -s "$T" -p 'test_*.py'

Four fresh Godot processes reproduce the same quantized [receipt](receipt.json), with 24 measured cases and a peak of 48 issued calls per fixture tick. Optional receipt and diagram arguments write only explicitly chosen outputs. No APK, PR, CI, stock deployment, editor export, device, game run or real route is implied.
