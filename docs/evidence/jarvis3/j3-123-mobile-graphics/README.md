# LR-123 A2 · Mobile village graphics readiness

Detached experiment and Godot preview; no stock village, terrain/fog patch,
runtime integration, J2 ripple logic, UI, APK, or CI. Uses inherited
J3-008 house, J3-010 plant LOD, J3-011 erosion, J3-013 light/fog, and J3-122
plant wind from **five exact published commits**. Of 21 read-only files,
every Git path binding, object ID, SHA-256 and relevant producer manifest
is checked by `sources.py`. The workload is a fictional fixed-camera
**399-instance** village with 30 houses, 299 plants, 69 rocks and a
neutral floor, not a claim about real placement or production density.

## Results

Two sequential Mesa **llvmpipe software** runs on the Linux host,
784×450 RGBA8 / depth24, two requested software worker threads. Each
run warms three frames per variant, then captures **60 paired samples**
with balanced seeded AB/BA order and equal phase within each pair.
`Submit` spans clear, parameter/buffer calls and draw issuance; it can
include synchronous driver work and is **not** an isolated CPU timer.
`Finish` spans the same start through `glFinish`; setup, capture/readback,
input and presentation are excluded. See [GLES 3.2 specification](https://registry.khronos.org/OpenGL/specs/es/3.2/es_spec_3.2.withchanges.pdf).
All non-timing metrics, parity hashes, and three output PNGs replayed
byte-identically. Timing variation and outliers are retained in
[`receipt.json`](receipt.json).

| Independent A/B | Work A → B | Run 1 submit / finish median (ms) | Run 2 submit / finish median (ms) |
|---|---|---|---|
| Same mixed LOD, individual draw → 18 m chunk instances | Draws 399 → 83; 33,026 triangles both | 4.436→3.326 / 10.634→8.867 | 3.838→3.053 / 8.275→7.277 |
| Both chunked, full → mixed LOD | 57,158→33,026 triangles; 79→83 draws | 6.630→3.391 / 12.545→8.505 | 6.118→3.146 / 11.697→7.971 |
| Same mixed LOD/chunks, fog off → simple depth fog | 83 draws / 33,026 triangles both | 3.219→3.056 / 7.783→7.297 | 3.102→3.456 / 7.816→8.418 |

- In the **same-content batch** pair, all 399 stable placements,
  transforms, source vertex bytes, shader, phase, order and camera are
  identical. RGBA bytes exactly matched at four phases. Dropping one
  house was correctly detected (813 different pixels). Calls are actual
  API invocations, not estimated engine draw-call counts.
- The **separate LOD** pair changes source mesh choices only, at fixed
  distance thresholds; 42.2% fewer submitted triangles, geometry-only
  mask IoU 0.972876 (ground excluded), 97.47% foreground coverage ratio,
  normalized RGB MAE 0.001845. 13,537 pixels differ as expected; not
  pixel parity, automatic LOD pop, or dynamic camera acceptance.
  More LOD variants slightly increased batches. Compare
  [full LOD](full-lod.png) and [mixed LOD](mixed-lod.png).
- The **separate fog** pass is lightweight shader depth smoothstep
  plus one color mix, inspired by the pinned fog reference, not
  Godot volumetric or exact depth-fog equivalence. 211,384 changed
  pixels with unchanged geometry and calls. Median direction flipped
  across repeats, so no fog speedup or cost result is claimed. See
  [mixed LOD with software fog](mixed-lod-fog.png).
- **One directional key, zero shadow maps/passes**; shadows were not
  benchmarked. Vertex-painted materials have zero material texture
  bytes; the actual color/depth attachments have a 1,411,200 B RGBA8
  and 1,058,400 B D24 logical minimum, respectively, at this resolution.
  All loaded vertex arrays total 128,160 logical bytes; one GLES
  transform plan uses 6,384 B. These are not allocator memory/VRAM
  measurements or estimates for the Godot UI or actual game.
- **Godot 4.6.3 exact native headless** loaded the ordinary standalone
  main scene and passed **8,308** resource/packing/position/culling/
  fog/shadow/control checks. 16 pure Python tests passed in each
  normal and optimized mode. The renderer variant exports
  `MultiMeshInstance3D` spatial groups and a one-write packed
  transform buffer. The exact application-side buffer digest,
  nonaligned matrix wire-order case, and 796 deformed-bound instance
  checks are verified. The dummy renderer doesn't return submitted
  GPU transforms; no graphical Godot/driver or device claim.

## Reproduce

Use Git, Python 3.10+, a locally available Mesa surfaceless EGL/GLES
implementation and official Linux Godot 4.6.3. From the package
checkout, use fresh temporary directory names, outside the worktree.
No checkout, engine export, system install, or game profile is required.

```sh
git init -q --bare /tmp/orom-mobile-producers.git
git --git-dir=/tmp/orom-mobile-producers.git fetch --no-tags --depth=1 \
  https://github.com/Khayom1/orom-game.git \
  96363f5bb3a42b1a391ff7ba8963b80f9cf0a1c9:refs/heads/house \
  c5ed58ebd8a3decc7a4949d0f76bb4a07e9ae454:refs/heads/vegetation \
  d1853e2b58ac9f336a852b2a7d45ee6627e4f6d6:refs/heads/erosion \
  edc77a06b09a18aa0ff455280c60f039b66c87e8:refs/heads/lighting \
  03966c6010b0c90b83cb1a0d2aeab90b71ecaa4f:refs/heads/wind

p=prototypes/jarvis3/j3-123-mobile-graphics
t=tests/jarvis3/j3-123-mobile-graphics
mkdir /tmp/orom-mobile-raster-evidence
LP_NUM_THREADS=2 python3 -B "$p/render_ab.py" --git-dir /tmp/orom-mobile-producers.git \
  --samples 60 --images /tmp/orom-mobile-raster-evidence
python3 -B "$t/run_native.py" --git-dir /tmp/orom-mobile-producers.git \
  --godot /path/to/official/Godot_v4.6.3-stable_linux.x86_64

# Optional graphical Godot preview; no performance claims.
python3 -B "$p/native_prepare.py" --git-dir /tmp/orom-mobile-producers.git \
  --destination /tmp/orom-mobile-preview
godot --headless --editor --path /tmp/orom-mobile-preview --import
godot --path /tmp/orom-mobile-preview
```

The preview uses **B** (solo/chunks), **L** (full/mixed LOD), **F**
(exact native reference fog off/on) and **Space** (wind play/pause).
Chunks are spatial, not one giant MultiMesh: Godot treats a MultiMesh
as one visibility unit. See [Godot 4.6 MultiMesh guidance](https://docs.godotengine.org/en/4.6/tutorials/performance/using_multimesh.html).
The native preview uses the mutable local plan only; explicit exact
path/hash changes remain integration gates.

## Safe next acceptance

Use the standalone batch case to investigate fixed-view and moving-view
native A/B on target Godot 4.6.3 before mounting any world paths.
Capture renderer draw calls/triangles, culling visibility and exact
phase/matched visual outputs; isolate renderer choice, shadows, fog,
LOD changes and vegetation streaming in separate tests. On a physical
Galaxy A35, only then test native Vulkan/Compatibility and thermal
steady-state with instrumented 33.3 ms p95 / 30 FPS target, followed by
higher refresh only if separated conditions and sustained performance
justify it. None of these thresholds is claimed passed by Mesa/headless.
No automatic shared world enablement or new authorization.
