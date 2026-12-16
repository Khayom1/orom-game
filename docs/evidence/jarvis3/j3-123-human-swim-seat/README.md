# LR-123 C5 · Waterline and Threshold

Two standalone visual extensions of the published [C5 human rig](https://github.com/Khayom1/orom-game/commit/d834991b5b2d38825b6149fc04fee526568db7dc): a front-crawl pose with a guarded water entry/exit blend, and a reversible stationary sill-to-seat transition for either side. The original 19-bone skeleton, rigid low-poly shell and six sockets remain byte-for-byte pinned.

![Native pose projections at the waterline, shore blend, sill brace and seat](poses.svg)

This is a CPU projection of the full native posed human mesh, with schematic static surfaces. It is not a GPU render or test of a real vehicle or water-body simulation.

## Replay and optional viewer

Use Python 3.10+, a local Git object directory already containing the producer commit, and the official [Godot 4.6.3 Linux x86-64](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable) executable:

```sh
T=tests/jarvis3/j3-123-human-swim-seat
python3 -B "$T/replay.py" --godot "$GODOT" --producer-git "$PRODUCER_GIT"
python3 -B -m unittest discover -s "$T" -p 'test_*.py' -v
python3 -B -O -m unittest discover -s "$T" -p 'test_*.py' -v
```

`$PRODUCER_GIT` is a bare store or checkout's actual Git directory, not a working tree. The runner verifies the original commit object, tree, parent, original receipt and all six runtime blobs before extracting them read-only to a temporary project. No remote, checkout, producer test execution or changes to producer inputs. It checks the exact binary hash and engine version, opens the demo headless for 560 frames, and runs two positive native probes around eight fault-injected copies. Default replay compares the [receipt](receipt.json) and sheet byte-for-byte; `--capture NEW_DIRECTORY` writes a separate pair. Add `--show` for the interactive synthetic stage (graphical desktop, Space to pause). Remove the preview programs and sample profiles from integration; do not use an imported root-level `project.godot`.

## Host integration boundary

The [versioned interface](../../../../prototypes/jarvis3/j3-123-human-swim-seat/interface.json) is deliberately separate from the published producer API. Put the original six runtime files in `producer/`; put `extension.tscn`, `environment_motion.gd`, `environment_input.gd`, `environment_readback.gd` and `poses.gd` in a sibling `extension/`. Add the entry to the tree before ticking it. The root transform stays owned by the host. Use only one visual writer for this skeleton: while this extension owns the pose, do not also call the producer's independent locomotion writer. Switching between externally owned visual modules needs a host handoff; the synthetic idle/return here is not that integrated handoff.

- **Packets:** strictly increasing positive frame sequence; timestep 1–50,000 μs; fresh geometry snapshot sequence equal to this frame, stable fixture ID/revision and unchanged marker values while active. Command tokens are positive and strictly increasing. The command evaluator consumes a new token even when that command is denied. An envelope, stale frame or newly faulting live snapshot takes precedence and never evaluates its command. `NONE` needs token 0. Frame/envelope errors and stale frames do not advance the pose. A change to a live geometry revision, re-positioned markers, moving or newly occupied seat, or lost host permission freezes the last valid local pose with no contact cues. No implicit resume with fresh geometry. `RESET_VISUAL` needs explicit host reset clearance and is a visual reset, not a seat exit or safe route.
- **Water:** a synthetic horizontal actor-local plane at y=0.52–1.03 m. The host owns water eligibility, movement, collision and shore preparation. A bounded 580 ms blend moves from neutral to an in-place crawl. A bounded phase drives alternating shoulder/hand paths and opposed kick; water cues are comparisons of native palm/head points to this plane. Exit requires `shore_clear` throughout the outward blend, while the water snapshot remains valid. No currents, waves, underwater breathing, water-scale terrain, actual displacement, or water-body detection.
- **Seat:** `sill_top`, `seat_surface`, `footwell` and `brace_grip` are actor-local vectors in metres. +X is actor right, +Y up, −Z forward. Layout is narrow: seat lateral magnitude 0.58–0.76 m, y≈0.42–0.50 m; sill lies on the same side, y=0.12–0.22 m; the footwell is 0.39–0.53 m ahead of seat; brace y=0.92–1.17 m. See source for full numeric bounds. Entry requires stationary, door/trajectory clear, empty seat and sufficient clearance in a 181-sample synthetic dry preflight. An optional finite, bounded local AABB rejects interference with conservative sampled outsole/pelvis proxies even when the host's clear flag is set. Actual fixture geometry, continuous collision, door state and surrounding obstacles remain host responsibilities. Contact cues come from sampled sole, palm and pelvis points, not actual support or mounting authority.
- **Seat exit:** only from the matching settled preview, with host occupancy `THIS_PREVIEW`, matching anchors/revision and valid clearance throughout. The pose reverses the same 1.38 s route. No moving entry, turning, door operation, occupancy change, seat reservation, mounting, posture driving control or camera transfer.

Neither extension imports stock world/water/vehicle data, mutates a player or NPC, changes J2 or J4 ownership, or makes a game rule decision. Do not wire contact bits directly to game authority. This package is ready for adapter review and in-world design, not ready to ship.

## Native evidence

- **1,196** adapter updates on a yawed/translated specimen, **7,176** independent socket comparisons, unchanged host transform and fixed metric limb lengths. The actual demo driver reaches all seven intended non-fault phases in 549 controlled ticks.
- Water: 6 phase wraps, 12/10 left/right palm-plane crossings, both palms verified above and below the plane, head-look point at least **62.718 mm above** in the steady sample, maximum opposed sole elevation difference **187.519 mm**. Water contact cues do not report floor or vehicle support. Maximum observed tracked-point step **46.782 mm per 10 ms**.
- Seat: for each side every one of **138** forward trajectory ticks had an outside, sill or well support cue. **42** brace cue samples per side. The downward native triangle witness measured the shoe underside within **0.292 mm** of the sill surface at predicted contacts. Independent projection of shoe vertices found no threshold penetration on these clips. Native exit reversed all tracked points within **0 μm rounded**. This is a sampled reversible pose, not valid collision for all vehicle geometries.
- Negative fixtures cover duplicate/stale sequence or geometry, nonfinite effort, changed anchors, missing shore support, motion/occupied seat, wrong-side sill, blocking box despite the clear flag, wrong exit occupancy and unsafe reset. Eight targeted code faults verify that guards, brace, and kick sequence are actually observed.

No stock integration, GPU or mobile/Android/Galaxy A35, APK, CI, device performance, or multiplayer verification.
