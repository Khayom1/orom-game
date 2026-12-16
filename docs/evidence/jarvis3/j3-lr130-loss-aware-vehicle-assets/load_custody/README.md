# LR-130: detached load custody

This fixture measures the **visual loading portion** of the exact frozen,
sanitized LR-127/128 yard. It reads only the public commitment
`b6a011458cda6d88faa7b4540b2dc9a8e040f846`, its released visual loader and
public byte manifests, and the related 40 original/packed visual roles. The
24 immutable `lr127_detached_demo01..24` keys and fictional paints/anchors
stay unchanged. No legacy or private registry, real save, world, player
control, physics solver, real-device or deployment claim.

## What is different

- **Eager control:** the unmodified released `stage_visual.gd` with the same
  public all-eight synchronous prewarm (all five roles) before the first
  attach. It already shares imported mesh and paint resources. The replay
  captures this real behavior, not a fictitious baseline that loads every
  asset anew for every car. Physics-driven car spawning is replaced by inert
  visual datums; it does not time the complete previous scene.
- **Staged controls:** the same exact glTF payloads and the separately pinned
  lossless GLB transport both run through `load_cache.gd`. An unloaded visual
  cannot attach. It uses
  [Godot 4.6 ResourceLoader](https://docs.godotengine.org/en/4.6/classes/class_resourceloader.html#class-resourceloader-method-load-threaded-request)
  with two in-flight paths maximum. It calls threaded get only after
  `THREAD_LOAD_LOADED`. The loop uses one request, one ready scene extraction,
  **or** one attach/LOD swap per process-frame turn. A ready vehicle is allowed
  to appear during the remaining queue. The engine's worker may deserialize a
  pre-imported PackedScene. Queue decisions, collecting it, instantiating the
  temporary import scene to extract its Mesh, assigning paint, and attaching
  or switching gameplay-view nodes are main-thread operations.
- Distant preview needs only `body_far` and `wheel_far`, i.e. 16 roles for the
  eight models. All 24 have visible geometry. When called for near, `body_near`,
  `wheel_near` and `interior_near` are added, warming eventually to 40 shared
  meshes bounded by the exact manifest. Far return uses those same known
  handles; it removes the current cabin node and does not evict all learned
  resources. A failed canonical role holds rather than substitutes art.
- Body, wheel anchors, roll pivots, wheel mesh nodes, and seat marker remain
  the same native nodes across near/far. External normalized pose may be set
  via the detached bounded `set_wheel_pose` preview interface; it does not
  simulate or infer steering, wheel slip, suspension, seating, or touch input.
  Native negative/positive checks verify rejection and pose preservation;
  **combined released driving + residency is not claimed**.
- There is one native Mesh per loaded model/role, plus per-native-RGB paint
  overrides cached across cars. Copies are material overrides, not duplicated
  geometry. Hidden far/near overlap in the eager baseline is distinct from
  the staged node count; cached warm roles are distinct from visible roles.

## Reproduce and interpret

```sh
python -B replay.py --git-dir /path/to/frozen.git \
  --godot /path/to/official/Godot_v4.6.3-stable_linux.x86_64 \
  --source-project /path/to/exact/public/candidate02 \
  --pack /path/to/verified/lossless-pack --repeats 3 --fault-control
```

The receipt evaluates 24 far → near → far visual states under all three
paths and verifies per-asset live geometry array hashes, triangles, AABB,
surface counts, painted overrides, per-instance placements, axle anchors
and seat positions. Separate warmed pose controls check that moving actual
native wheel nodes keeps the exact transforms through two LOD transitions.
The negative starts a new process after removing one import remap in the
disposable project: that canonical resource must fail closed before any
synthetic body is visually mounted. The source path and packed sibling are
never modified. Browser or account data is not used.

Each benchmark process is cold for Godot object/cache state but uses a
pre-imported temporary fixture and an ordinary potentially warmed OS page
cache. The 240-fps pacing cap keeps the phase comparisons consistent; reported
wall spans **include** waits and are not a GPU FPS benchmark. `cold.max_main_step_us`
means the largest timed main-thread loading/swap budget step, not an end-to-end
render-frame deadline guarantee. Absolute timings vary with worker/CPU
scheduling; fewer hitch-sized steps can still make the full yard appear later.
Storage figures separate encoded visual assets on disk and imported scene
files; raw GLB savings do not imply imported-scene or GPU savings. Mesh-array
payload estimates sum unique linked native arrays and do **not** measure all
driver/internal allocations (headless VRAM commonly reports unavailable/zero).
Godot's OS static-memory monitor is reported separately and includes other
engine activity. No A35/Android, low-memory device or thermal conclusion.

Use `python -B -m unittest -v` and `python -BO -m unittest -v` in the detached
workspace with the pinned public stage, Git source, and test pack available.
`--preflight-only` hashes/validates bounded files without invoking the engine.
