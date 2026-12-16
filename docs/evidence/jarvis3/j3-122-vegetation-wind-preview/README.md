# J3-122 · Standalone vegetation wind preview

J3-010 producer `c5ed58ebd8a3decc7a4949d0f76bb4a07e9ae454`, tree
`f7787893536a30cf2ccd4dc4190afc5ba901892a`, is an immutable read-only input.
The staging tool checks the exact commit/tree, all seven path-to-Git-blob
bindings and payload SHA-256s. It copies six unmodified meshes and their
manifest into a **new disposable project**. Nothing is copied into OROM.

## Preview and limits

The upper/back row is **near**; the lower/front row is **far**. Left
to right: juniper, sage scrub, and alpine cushion. Both LODs share phase,
wind amplitude, inverse height and paint behavior. `Space` pauses/resumes;
`Left` and `Right` step one fixed tick; `Home` resets and pauses.

The bend samples the source glTF vertex alpha as a weight, not opacity.
RGB remains opaque paint. One sine per vertex, one square weight, no
textures, no transparency, no loops, no added geometry, no extra vegetation
passes or shadows, and no per-plant simulation. At 60 visual ticks per
second, the common cycle is exactly 240 ticks (4 s). The three species'
maximum horizontal tip displacements are **0.150 / 0.045 / 0.012 m**.
Zero-weight roots and vertical coordinates don't move. A simple analytic
normal shear follows the deformation, and each bound adds a 0.17 m
culling margin. Each asset uses one primitive; 576 triangles total,
three species materials, six vegetation instances. The preview includes
a stage and text separately. This is a static workload bound, not FPS.

## Reproduce

From the root of the successor source checkout, use Python 3.10+,
Git, and the official Godot 4.6.3 Linux binary. Use a disposable directory
outside the checkout for the fetched bare objects and preview project.

```sh
git init -q --bare /tmp/wind-producer.git
git --git-dir=/tmp/wind-producer.git fetch --no-tags --depth=1 \
  https://github.com/Khayom1/orom-game.git \
  c5ed58ebd8a3decc7a4949d0f76bb4a07e9ae454:refs/heads/producer

p=prototypes/jarvis3/j3-122-vegetation-wind-preview
t=tests/jarvis3/j3-122-vegetation-wind-preview
python3 "$p/prepare.py" --git-dir /tmp/wind-producer.git --output /tmp/j3-wind-demo
godot --headless --editor --path /tmp/j3-wind-demo --import
godot --path /tmp/j3-wind-demo
python3 "$t/run.py" --git-dir /tmp/wind-producer.git --godot /path/to/Godot_v4.6.3-stable_linux.x86_64
# Optional software reference, no display, no Android or GPU requirement:
python3 "$t/run.py" --git-dir /tmp/wind-producer.git --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 --egl
```

Use fresh names if either temporary path already exists. The test runner
checks the official executable SHA-256 and uses a disposable profile.
The optional renderer uses locally available Mesa EGL/GLES libraries.
No package or display installation is needed for the headless tests.

## Evidence and explicit holds

- **Godot 4.6.3 (exact)** isolated import, scene main entry point and
  117,290 headless resource/geometry/camera/keyboard/phase/CPU-equation
  predicates passed. The importer retained vertex RGB/alpha on all six
  meshes. Three species materials are shared across LODs. Four faulty
  copies (root movement, phase freeze, cull margin loss, and transparency
  write) were refused. 16 independent Python checks passed per normal
  and optimized mode.
- **Direct GLES3 software reference**: Mesa llvmpipe compiled the
  unchanged stage bodies in a small GLSL ES adapter, then returned
  12,096 vertex/normal transform samples. 1,428 root samples were
  bit-exact; maximum position component error versus the independent
  CPU oracle was 5.75e-8 m. Opposite phases changed 10,636 pixels and
  tick 240 reproduced tick 0 byte-for-byte. The two PNGs show the
  actual software raster output, not Godot screenshots:
  [phase 060](egl-phase-060.png), [phase 180](egl-phase-180.png).
- Native Godot headless accepted the shader resource and exercised real
  imported meshes; it used no framebuffer. The optional GLES evidence
  checks the exact stage math but supplies a reference camera and simple
  lighting, not Godot's raster pipeline. No graphical Godot/device,
  shader timing/GPU/thermal, world mounting, LOD switching thresholds,
  physical wind/collision or performance validation. No APK, PR, CI,
  release or stock changes by this package.
