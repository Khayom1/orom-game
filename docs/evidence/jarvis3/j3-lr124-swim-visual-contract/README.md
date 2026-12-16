# LR-113-A / LR-124 · Detached swim visual contract

A native witness of the released **information-only** swim scope. The original C5 rig swims in a fixed toy fixture under its own preset script. An offline collector reads native pose records, never drives the rig, and emits only the fixed text `toy_swim_pose_agrees` for a valid predeclared toy pair. Raw packets do not join. Every result keeps all nine action/authority flags false, including `may_command_visual`.

![Actual native head and palm socket trace, against the predeclared horizontal waterline](trace.svg)

The lines are actual C5 marker measurements, not a render, a live HUD, or proof of water, support or terrain. No J2 classifier, adapter, raw producer, stock project, camera, actor physics, shoreline effects, device or game code ran in this experiment.

## Inputs and custody

- Reciprocal [LR-124 ledger](https://github.com/Khayom1/orom-game/blob/a58a9f80917050b6cda9dce8d2f3796e93232d90/LIVE_REQUESTS.md): new derivative scope only, no original producer or shared writes.
- J2 [swim visual information boundary](https://github.com/Khayom1/orom-game/commit/e06bf3f36bf7210946a4b0a61ddf103053df3c6e) tree `9a495325081a9d3dfa5261fbc694bc10a1633f57`: all 13 added Git blobs verified; author/peer are read-only preimages. The peer’s 185 controls were **175 holds, 10 fixed text labels, zero raw admissions**. This package consumes that evidence without executing or reproducing the J2 classifier or peer verifier.
- Original [C5 visual](https://github.com/Khayom1/orom-game/commit/603fa29c489ac322b9cd8bd7e84c32725943a54d) and [C5 human rig](https://github.com/Khayom1/orom-game/commit/d834991b5b2d38825b6149fc04fee526568db7dc): their exact receipts and eleven runtime dependencies are extracted into a temporary project. The published files themselves are unchanged.

## Contract under observation

Only harness-created sample references are recognized, and the gameplay-side and visual-side arguments must be the **same object**, not different objects with equal values. Their local predecessor must be from the same predeclared fixture; gameplay ticks must be consecutive and visual sequences increasing. In the cases tested the two fixture roles deliberately reuse visual fixture/revision numbers; this never joins actor roles. Receiver, world, epoch, role, valid active/wet advisory fields and visual stage/result/fault/token are checked. Native J3 command/geometry/input/readback samples are immutable evidence copies, including nested maps. The pointer registry is local to the disposable probe, not a security boundary or authenticated history; it does not create a production API. The game-side row is a synthetic fact sheet from the harness, **not output from the J2 producer**.

The steady native visual witness accepts only the independently scripted 0.78 m horizontal plane; nearby real relative values must not enter as fixture data. It also rejects nonquiet commands, mixed seat contact/occupancy, nonsteady stages or invalid phase values, invalid sockets, and stale echoes. A duplicate command token on a new valid C5 frame can advance C5’s **own** visual phase; its resulting packet cannot give this collector the fixed label. The collector has no scene-node input or other action sink. The existing rig acts before the collector and is never called by it.

Separate native coordinate controls preserve the previous negative observations without any conversion adapter:

| Fixture input to unchanged C5 | Observed status |
| --- | --- |
| Raw world lake 0.0 m or raw creek 84.5 m | `INVALID_GEOMETRY` |
| 1.03999996 m local lake contrast (binary32 origin) | `INVALID_GEOMETRY`, despite the independent positive J2 advice for that immersion |
| 0.98999786 m local creek control | C5 can enter its isolated visual fixture; this collector rejects it as non-toy data, even with fixture-shaped records |
| Same C5 fixture, +20 μm actor motion and −20 μm local plane update | `REVISED/FAULT_HOLD`, zero contact bits |

This is not permission to adapt any raw level, use the same-origin scenario in play, reinterpret the role cutoffs, or infer `water_safe`/`shore_clear` from J2 advice. The earlier pinned native contrast used fixture-supplied beds, not live native contacts. Only J2 and the designated integration owner can establish real world, motion, support, receiver/role/epoch and writer authority.

## Replay

Requires Python 3.10+, Git and the exact official [Godot 4.6.3 Linux x86-64](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable). The local bare or `.git` directory must have the J2 boundary, C5 visual, and C5 human commits. No network is used.

```sh
T=tests/jarvis3/j3-lr124-swim-visual-contract
python3 -B "$T/replay.py" --godot "$GODOT" --git-dir "$EXACT_GIT"
python3 -B -m unittest discover -s "$T" -p 'test_*.py' -v
python3 -B -O -m unittest discover -s "$T" -p 'test_*.py' -v
```

Native positive runs bracket eight faults: distinct shared-sample objects, wrong role, wrong epoch, opening a raw lane, widening the fixed plane, enabling a visual command flag, admitting an echoed native stale result, and letting snapshots remain writable. The [captured receipt](receipt.json) is compared byte-for-byte, along with the generated trace. `--capture NEW_DIRECTORY` saves a separate pair.

**Result:** 383 native ticks; 200 plotted frames; 42 native holds, three fixed offline labels, zero raw admissions or property reads, and 405 checks that action flags remained false. The three labels are the two declared fixture roles and an extra sealed-copy control, not actor-role authority. Actual same-frame attachment error rounded to 0 μm in this fixture. The head-look marker stayed **62.719 mm or more above** its synthetic plane while both palms crossed it. No GPU, physical A35, Android, APK, CI, stock integration, migration, release, cost, or real water/seat observation.
