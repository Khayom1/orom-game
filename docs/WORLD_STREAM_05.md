# Rural terrain streaming

`game/world_stream.gd` builds the rural height field as the observer moves. The
original 240 × 240 metre shoreline and Sarband rectangle stays resident and
keeps its existing meshes and collision. The streamed district uses the metre
coordinates and surveyed roads in `game/rural_layout.gd`; its bounds are
1,536 × 2,048 metres.

## Runtime contract

Construct the resident shore before configuring the streamer. Add the streamer
to the scene, call `configure(null)` for its shared PBR material, then update
its observers. A supplied material can replace the default. An optional height
callable must be a pure, thread-safe function: it must not read or mutate the
SceneTree, rendering resources, physics resources, or other mutable objects.
The default is `RuralLayout.height`.

| API | Meaning |
| --- | --- |
| `create_material()` | Creates the district shader material using the existing, cached shoreline PBR textures. No new source texture is downloaded. |
| `configure(material, height_callable = Callable())` | Stops previous work, then starts a new streaming session. `null` selects the standard material. |
| `set_observers(positions)` | First position determines the visible ring. Every accepted position requests near collision. Invalid/outside positions and points less than 8 m apart are discarded; at most eight observers are accepted. |
| `pin_ground(position, radius, seconds)` | Requests temporary approach collision and returns its **current** readiness. It neither teleports an actor nor claims that queued work has finished. |
| `is_ground_ready(position)` | Reports actual attached collision after a physics frame has synchronized it. The resident legacy rectangle is ready without being rebuilt. |
| `is_area_ready(position, radius)` | Checks every streamed part intersecting a footprint, including parts whose cell centre lies inside the old rectangle. Nonfinite requests fail. |
| `update_climate(conditions)` | Updates the PBR material's wetness from the same climate dictionary used by the world. |
| `diagnostics()` | Returns live/peak resources, LOD counts, queue length, worker and main-stage timings, memory estimates, and budget overruns. |
| `shutdown()` | Joins the active worker and clears owned nodes, requests and arrays. SceneTree exit also joins; it does not modify a child list that is already exiting. |

Movement integration must require `is_area_ready` for the next player or vehicle
footprint. When it is false, stop forward movement and request an approach pin;
continue after real collision is ready. The module does not move actors onto
an analytic height or hide a loading gap by teleportation. Readiness also fails
at the outer district boundary.

## Bounded resources and scheduling

| Resource | Bound or policy |
| --- | --- |
| Cell size | 64 m, clipped exactly at the world and legacy boundaries |
| Near collision | Cells intersecting 80 m around every observer; 2 m terrain grid |
| Medium visual ring | Up to 192 m from the first observer; 4 m grid |
| Distant visual ring | Up to 384 m; 8 m grid |
| Whole-world backdrop | One additional visual-only mesh at 32 m sampling, using the same worker; no physics |
| Observer union | Eight validated positions; near collision is prioritized before distant rendering |
| Temporary pins | Four; radius at most 64m and lifetime at most five seconds |
| Resident streamed cells | Hard maximum 384, including cells awaiting removal |
| Physical streamed cells | Hard maximum 240; the district has 768 grid locations before legacy clipping |
| Worker concurrency | One numeric job; obsolete results are discarded after it finishes |
| Main-thread finalization | One stage per frame: mesh creation, shape creation, then scene attachment |
| Main-stage target | 2 ms **soft** budget; native engine calls cannot be preempted, and overruns are recorded |
| Unload hysteresis | 16 m resident-only retention strip and 1.8 s absence delay; one expired cell is detached per ordinary frame |
| Terrain shadows | No per-cell shadow-casting pass; ordinary lighting and received shadows remain |

The worker computes packed vertices, indices, material masks and height samples.
It never constructs a scene node, mesh resource, collision resource or server
object. Cached height samples also supply interior normals, avoiding four
additional expensive height-field evaluations for every interior vertex.
Boundary normals use the same sampling distance at each LOD.

A coarse backdrop covers the rest of the district beyond the detailed ring,
so a long camera view does not reveal an absent landscape. It uses the same
height function and world coordinates. A 24 × 32 R8 texture records which cells
have visible detail; the backdrop shader discards those cells. This 768-byte
coverage map prevents coincident surfaces and leaves remote-only physics cells
visible through the coarse backdrop. The complete-world mesh is one additional
render object, is built only after current near-collision requests, never owns
collision, and is released when the final observer leaves.

Internal 64m coverage boundaries also carry render-only HLOD skirts. They close
the case where coarse interpolation sits above the adjoining fine edge during
loading. A two-neighbour coverage check suppresses these walls when both sides
have the same detail state. The resulting whole-world mesh remains one render
object and owns no physics; its measured array budget and focused regression
are documented in `HLOD_SEAMS_05.md`.

Regular near cells use `HeightMapShape3D`. Their static shape is scaled uniformly
in all three axes and the height data is inversely scaled, so one metre in the
world remains one metre in physics. This follows GodotPhysics' uniform-scaling
requirement. The irregular pieces adjoining the old shoreline retain exact
triangle collision and its actual boundary vertices. Render-only 64 m skirts
cover coarse/fine mesh cracks; skirts never enter collision data.

Main-thread attachment can briefly exceed the 2 ms target on a busy machine.
Diagnostics expose separate mesh, shape, attachment, unload and reconciliation
maxima instead of reporting the target as a measured guarantee. The hard
resource/concurrency limits are separate from this timing target. When a limit
prevents an additional collider, readiness remains false.

## Materials and source assets

`shaders/rural_terrain.gdshader` is original project source. It uses interpolated
vertex masks derived from the real surveyed road and terrain height: red is
road coverage, green is steep rock, and blue identifies the biome. The fragment
shader does not loop over the road graph. Macro variation, gravel, soil/rock
normal maps, roughness and residual climate wetness share textures already
listed in `assets/visual/asset_manifest.json` and `assets/surfaces/sources.json`.
Their existing source licenses and notices remain applicable.

## Reproduce the native checks

Use the pinned Godot 4.6.3 build and already prepared/imported assets:

```sh
timeout 90 godot --headless --path . --script res://qa/world_stream_test.gd
```

The required marker is `OROM_WORLD_STREAM_OK`; process exit must be zero and
the log must contain no script/engine errors. The test writes
`build/world-stream.json`. It constructs the real 100-mesh resident shoreline,
then checks the following behavior in a live physics world:

- A standing capsule follows the surveyed exit and valley road for more than
  110m, crossing the old/new seam without changing position by teleportation.
- Readiness is withheld for cold collision and for the frame in which a new
  collider is attached; the old rectangle is not overlapped by new triangles.
- The original edge meets actual new collision, while visual skirts remain
  absent from physics. Regular heightmap support is checked against real mesh
  triangle samples, including physical metre scaling.
- All three actual mesh resolutions are present. Distant visual cells have
  no collider; a remote observer gets collision without a distant render pass.
  The complete-world visual backdrop and its tiny detail-coverage texture are
  also checked without granting any distant physics readiness.
- Removing an observer removes actual physics and releases weak references
  to the mesh and terrain shape. Temporary approach pins expire.
- Retargeting a running job discards its obsolete output. Eight separated
  observer centres receive ground. Repeated region changes stay within the
  cell, collider and worker limits.
- Complete unloading returns resource counts to zero and checks actual static
  memory. Both explicit shutdown and real SceneTree destruction join a worker
  that was still running.

These are Linux native-engine tests, not a Galaxy A35 performance measurement.
The JSON contains the exact engine version, wall time, live resource samples,
measured memory and stage timings. The full game's Android lifecycle, rendered
appearance, suspension and LAN integration are separate required checks.

## Practical limits

Cold distant terrain takes time to prepare; approach readiness is mandatory.
The main observer sees a bounded 384 m detailed terrain ring, with a coarse
whole-district backdrop beyond it. This is not a claim that every distant
metre has close-up detail or loaded physics.
Physics is loaded around the validated observer union; unloaded people's
abstract life records belong to the separate rural-life system. No measured
30/60 FPS, hardware thermal behavior or physical-device memory result is claimed
by the terrain test alone.

Implementation references: Godot 4.6 [thread-safe APIs](https://docs.godotengine.org/en/4.6/tutorials/performance/thread_safe_apis.html),
[Thread lifecycle](https://docs.godotengine.org/en/4.6/classes/class_thread.html),
and [HeightMapShape3D scaling and collision](https://docs.godotengine.org/en/4.6/classes/class_heightmapshape3d.html).
