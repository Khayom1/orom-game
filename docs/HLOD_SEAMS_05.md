# Closing coarse-horizon loading transitions

## Observed defect

Actual full-world Bogiston/orchard captures showed narrow sky-colored strips
where loaded detail met the coarse horizon. The conspicuous strips disappeared
in a fully settled world, with 136/141 cells, all three LODs, empty queues, and
no worker/finalizer. That makes them a visible loading-transition defect; it
does not make them harmless to a player moving through the world.

Native sampling of all 2,977 internal coverage-grid segments found coarse 32m
edge interpolation as much as 9.093m above a corresponding fine vertex. A fine
chunk's downward skirt cannot fill a gap **above** its own edge. The original
whole-world HLOD had skirts at its outer/legacy boundaries, but none at the
internal 64m lines where its coverage texture can discard a loaded cell.

## Render-only correction

The HLOD now adds downward walls at those internal coverage lines, reusing its
original top vertices. Both triangle windings let either neighbouring cell be
the loaded side. Only lower wall vertices carry an extra UV2 axis; interpolated
wall fragments sample the coverage texture 2cm to each side of that boundary.
The shader discards the wall unless exactly one neighbour has visible detail.
Ordinary terrain has a zero edge attribute and retains its existing coverage
rule. Fully coarse and fully detailed neighbours need no wall.

This does not alter heights, road geometry, terrain physics, the legacy
rectangle, fog, streaming distances, worker limits or collision readiness.
The numerical worker still creates no Nodes or server resources.

| Complete HLOD | Before | With internal skirts |
|---|---:|---:|
|Vertices|4,322|7,412|
|Triangles|7,228|19,136|
|Estimated mesh-array bytes|363,344|763,296|
|UV2 edge-attribute bytes|0|59,296|
|Coverage texture bytes|768|768|
|Render objects|1|1|
|Physics faces/heightmaps|0|0|

The added budget is 3,090 vertices, 11,908 triangles and 399,952 array bytes. It
stays below the retained 12,000-vertex gate and a 1MiB array budget. Reported array
bytes are not a claim about total driver allocation or device memory.

## Validation and pending evidence

Before the host reset, the unchanged source failed five focused edge/topology
assertions; the corrected source passed all 14 native assertions in 2.899s,
clean exit 0. The check included actual RenderingServer buffer allocation,
native physics absence and resource retirement. Its transition A/B render was
interrupted by host loss; **no success is claimed for that uncollected run**.

Recovered source adds two explicit grid/bounds checks requested during review,
for 16 total. They verify that coverage samples remain in the immediate two
neighbours and the added wall vertices remain on internal 64m lines outside
the legacy area. All earlier assertions are retained. Fresh execution and
actual transition/settled captures are required after reconstruction.

Fresh reconstructed source subsequently passed **16/16**, clean native exit 0,
in 3.229s with the independently verified pinned 4.6.3 executable. The actual
reports are `build/world-stream-seam-recovered.log` and
`build/world-stream-seam.json`.

The recovered actual transition A/B subsequently completed **6/6** image
checks. Inspection of `build/seam-pair-bogiston-{before,after}.png` and
`build/seam-pair-orchard-{before,after}.png` confirms that the visible blue/dark
loading cuts close. The Bogiston foreground rectangle (440,550)–(840,710) has
64,000 byte-identical pixels, so the correction does not cover that loaded
foreground. Orchard leaves and shadows still move with shader TIME; their
pixel differences are not attributed to terrain. The temporary vertical
texture on a coarse boundary is visible during loading; this is coverage,
not a claim of seamless geomorphing or improved mountain detail.

The actual renderer was **Compatibility / OpenGL3, llvmpipe LLVM 19.1.7**.
The report records reference and current source hashes in
`build/seam-pair-render.json`; `build/seam-pair-pixel-audit.json` records the
foreground comparison. No Vulkan or physical Android result is inferred.

## Retained walking fixture and the new creek

The recovered 43-check streaming suite initially passed 42 checks and failed
the old road-walk assertion by 2.489m. Its isolated world built the shore and
terrain but omitted the new physical bridge over the newly incised creek.
That failure is preserved in `build/world-stream-before-bridge-fixture.json`
and its log; it was not dismissed as a timing failure.

Before changing the fixture, the actual main scene and production Player
walked the retained route using shipped keyboard input, with one disclosed
initial placement. The completed `qa/rural_walk_test.gd` proof passes **5/5**:
150.021m continuous travel, maximum feet-to-support error 0.01327m, maximum
step 0.03928m, and **348/348** physical deck contacts where the creek bed is
below the bridge. The player does not enter swimming on the deck. At dry
approaches the deck and road overlap, so either real collider can support feet;
the report preserves those collider counts separately.

The retained streaming fixture now creates the three shipped bridge nodes
only during its road walk and compares `Rural.walk_height`, as the product
does. It removes those nodes before all existing terrain-only ray assertions.
The original 20cm tolerance is unchanged. All **43/43** checks then passed,
clean native exit 0 in 33.10s; the maximum walk error was 0.02712m. Heightmap
accuracy, collision coverage, memory bounds and worker teardown checks were
not removed or relaxed. This is a fixture adaptation to the real new bridge,
not a change to runtime terrain physics.

```sh
timeout 80 godot --headless --path . --script res://qa/world_stream_seam_test.gd
timeout 120 godot --headless --path . --script res://qa/world_stream_test.gd
timeout 100 godot --headless --path . --fixed-fps 60 --script res://qa/rural_walk_test.gd
```

Markers: `OROM_WORLD_STREAM_SEAM_OK`, `OROM_WORLD_STREAM_OK` and
`OROM_RURAL_WALK_OK`. A marker alone
is insufficient: clean process exit and absence of script/engine errors are
required. The focused JSON is `build/world-stream-seam.json`.

`qa/rural_terrain_capture.gd` renders actual 1280×720 main-scene Bogiston/orchard
cuts. `--transition` pauses the real streamer when near physics and HLOD are
ready, exposing the legitimate intermediate coverage state. `--settled` waits
until all demanded LODs finish; it suppresses intermediate viewport rendering
during staged preparation, then renders the complete result. Neither mode
measures loading latency or hardware FPS. Automatic delivery is disabled only
in these inspection fixtures to keep the observer stationary.

Optional `--reference` and `--stream-reference` arguments render the retained
old shader/HLOD in the same frozen scene before the current pair. Every scene
object, fine mesh, camera, clock and collision stays the same. The report records
actual renderer/adapter and both source hashes; shader TIME may still move leaves.
No prepared photograph replaces the actual engine frame. Local GL evidence
must not be relabeled as Mobile/Vulkan; final Android/Vulkan CI remains required.
