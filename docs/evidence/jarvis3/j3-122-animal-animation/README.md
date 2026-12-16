# LR-122 · Feather & Fleece

A standalone, real-time Godot animation study for the original [J3-014 rigid parts](https://github.com/Khayom1/orom-game/commit/2ef22cd0b9fc7843c207ddf705ee0c94f5574318). The bird flaps while the sheep breathes, looks around, eases into a four-beat walk in place and settles back to idle. **This is a preview, not gameplay.**

![Three sampled poses with hoof contacts measured from the mesh](poses.svg)

The sheet uses a separate orthographic view per animal, the actual imported mesh positions, flat vertex colours, simple normal-based shading and painter's sorting by triangle centroid. Green circles indicate grounded legs 0–3; gold means lifted. It is a static CPU diagram, not a screenshot or an occlusion test.

## Run it

Requires Python 3.10+, Git, the official Linux x86-64 Godot **4.6.3** executable, and a local object store already containing producer commit `2ef22cd0b9fc7843c207ddf705ee0c94f5574318`. From this branch's root:

```sh
T=tests/jarvis3/j3-122-animal-animation
python3 -B "$T/replay.py" --godot "$GODOT" --producer-git "$PRODUCER_GIT"
python3 -B -m unittest discover -s "$T" -p 'test_*.py' -v
python3 -B -O -m unittest discover -s "$T" -p 'test_*.py' -v
```

`$PRODUCER_GIT` means a bare Git directory or a checkout's actual `.git` directory, not a working tree. The replay is offline: no network or checkout. It checks the binary, producer commit, tree, parent, manifest and all eight runtime blobs before importing into a disposable project. No generator from the producer is executed. A fresh editor import, a six-frame run of the configured main scene and two probe processes bracket seven intentional faults in isolated copies. A normal run compares the resulting [receipt](receipt.json) and sheet byte for byte. Use `--capture NEW_DIRECTORY` for a new pair of files instead.

**To watch:** add `--show` on a graphical desktop. This opens `preview.tscn` after the checks. Space toggles play/pause, Left and Right pause and step by 25 ms, Home returns to zero. Close the window to release the disposable copy. The prototype directory deliberately does not duplicate its seven glTF inputs or the scene they instantiate. Use the runner rather than opening that directory as-is.

## Motion and checks

- All poses derive from a signed integer microsecond clock reduced modulo eight seconds before any float conversion. There is no accumulation of incremental rotations. Every 500 ms the wings mirror a two-harmonic stroke; the body bobs and the tail follows out of phase.
- The 2 s sheep idle includes head pitch/yaw and breathing. A half-second ease at 1.5 s enters five full 1 s strides. A half-second ease at 7 s returns to idle. Each leg spends 62.5% of the stride in stance, with quarter-stride offsets between the authored leg indices. Each embedded hip can slide vertically to compensate for breathing and the rotating rectangular hoof's lowest corner. The legs stay rigid.
- The native probe observes live process movement, keyboard controls and six clock reductions including both signed 64-bit limits. It seeks **3,201 poses**, including both sides of the loop, at 2.5 ms spacing. It inspects ten imported mesh instances (450 triangles including reused legs, 378 unique source triangles). A separate 40 ms sampling pass checks the points against the active camera with an eight-pixel inset: 271,350 projections.
- At the sampled poses: **16 flaps**, 1.048 m wingtip vertical range, 67 mm peak clearance on all four hooves, 329 mm fore/aft sole-centre range per hoof, at least two supporting hooves and no measured penetration at a 10 µm tolerance. During full-speed walk, 5,020 stance and 2,940 interior swing checks use the lowest transformed vertex of each leg. First-stride peak times by leg index: 812.5, 562.5, 312.5 and 62.5 ms. The largest tracked point step was 20.473 mm; the final-to-repeat step was 20.422 mm. These are sampled displacements, not physical speed limits.
- Negative controls reject stopped playback, an inverted wing, a 24 mm sunken foot, incorrect gait phases, signed remainder in place of positive clock wrap, a frozen idle pitch and a cropped camera. The two unmodified runs must agree on the quantized trace, metrics and diagram.

## Boundary

Desktop headless execution only. No display was available to assess the shaded viewport, GPU shadows or actual input hardware. The models remain low-poly blockouts with no skinning, anatomical joint deformation, root travel, terrain IK, planted world-space walk, animation state machine, AI, sound or live livestock data. This did not load or modify a game world, change the producer, run mobile or performance tests, produce an APK or start CI.
