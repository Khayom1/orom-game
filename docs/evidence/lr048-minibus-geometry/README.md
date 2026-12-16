# LR‑048 · Main-thread geometry pilot for white Rohbalad

**Source-only / unverified.** No binary is present, so all vehicles use the
original factory. Exact base `f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8`
([review #38](https://github.com/Khayom1/orom-game/pull/38)). This is not a
descendant of the [rejected PackedScene experiment #47](https://github.com/Khayom1/orom-game/pull/47).
It does not assert an engine fix, a reduction in cold spikes, or an Android
result. Do not bundle any geometry until the native and export gates pass.

## Initial native result (rejected)

On exact source `efbb812935b143190a734a787ac921464d8d296f` with official
4.6.3.stable.7d41c59c4, the isolated generator compiled and deliberately
stopped at the first shell surface: `Unsupported or oversized author surface in shell`.
No binary or runtime benchmark was produced. The exact engine source
[adds tangents whenever normals exist](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/rendering_server.cpp#L1114-L1118);
its readback returns four Float32 values per vertex. The initial typed allowlist
did not recognize those tangents. The original error did not identify which guard
failed first, so another missing field or size limit is not ruled out. This revision
retains the confirmed tangent data explicitly and
rejects missing, truncated and nonfinite values without changing any budget,
material, physical behavior or parity gate. Remaining budget fit and
round-trip parity are unverified. A source fix is not an accepted bake.

## Design

Only the two existing white minibus bays may use the optional single recipe.
Exact same meshes come from original Rohbalad art via the offline generator.
The civilian roster, every other vehicle, LAN, physics, collision, interactive
door and wheel assemblies, player controls, distances and saves are unchanged.
No hidden model appears and no parking admission waits for optimization:
missing, invalid or incomplete art immediately uses the preexisting factory.
There is no extra world startup preload or background ResourceLoader worker.

The isolated baked file is a plain `Resource` with a fixed version, palette and
array of bounded byte chunks, never a PackedScene or a serialized render
resource. Runtime checks its expected fixed installation path, maximum 256 KiB
compressed size, strict 15-part index, 4 surfaces per part, 384 KiB per
encoded surface, 2.25 MiB aggregate encoded data, 8,192 vertices and 24,576
indices per surface. Variant decoding disallows objects, checks expected mesh
array slots and index bounds and validates finite mesh positions, normals and tangent components.
It is a repository-generated asset only, not a format for untrusted uploads.

Visitors inside a fixed 126 m radius of either saved white minibus position
trigger optional warmup. All resource loads and ArrayMesh work are on the main
thread. A stage visits at most one file read, one surface decode, or one surface
upload per render frame, never two. 2 ms is a diagnostic target for each stage,
not a guaranteed preemption deadline; a slower single operation is recorded in
the tail and can reject the approach. A builder publishes only the fully
prepared immutable set; Model's preexisting cached-mesh branch recreates
fresh movable nodes with otherwise original configuration. No shadow, render
range, textures, renderer settings or previous acceptance tests are weakened.

## Gates

1. On a fresh official Godot 4.6.3 sandbox: run
   `godot --headless --path . --script res://tools/bake_minibus_geometry.gd`,
   independently with `-- --comparison` as well. Require byte equality
   and exact source/model/engine provenance. Check the isolated binary contains
   only CPU data and is within budgets; do not publish it otherwise.
2. Run `qa/minibus_geometry_parity_test.gd`; require exact ordered mesh arrays,
   formats, effective materials, render visibility, authored transforms
   and hinge isolation, malformed input rejection, and exact fallback.
3. Copy `qa/minibus_geometry_trace_test.gd` unchanged into the exact base's
   ignored `build` directory. In alternating cold independent profiles with
   `--headless --fixed-fps 24`, follow the same actual Player approaches to
   Sarband, Chashmasor and Sarband. The prewarmed run must enable the fixture's
   `-- --require-prepared` assertion and report the same three exact vehicles
   in order. Fail on any native warning/error even if exit code is zero. Keep
   startup, combined time, median/p95/peak, actual per-target attachment load/
   create/apply costs, warmup stage costs, and real Linux process peak RSS.
   Do not accept a smaller attach median at the cost of slower startup/travel
   or materially larger tail and peak RSS.
4. Retain PASS for the stock minibus, normal Main 21/7, real solo controls and
   checkpoint recovery, and unchanged four-stock-car LAN. Verify the unsigned
   pack and eventual approved physical A35 rendering/performance separately.
   These desktop headless tests cannot measure Android FPS or GPU memory.

[Godot 4.6 ArrayMesh](https://docs.godotengine.org/en/4.6/classes/class_arraymesh.html),
[Thread-safe APIs](https://docs.godotengine.org/en/4.6/tutorials/performance/thread_safe_apis.html),
and [ResourceLoader](https://docs.godotengine.org/en/4.6/classes/class_resourceloader.html)
are the engine API references. Avoiding the previous concurrent resource path
does not by itself prove the source of the dummy renderer's invalid RID.
