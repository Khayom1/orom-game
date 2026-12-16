# LR-123 B4 · Rain and wind cues

A **standalone Godot exhibit** for a small synthetic clay yard. A drizzle streak can hit a native puddle surface, then leave a short ring. Smoothed gusts tilt and advect rain and drive the amplitude of the original sage-scrub sway shader. They never change the prescribed rain emission rate. This concerns visual cues only, not a wind or hydrology model, the weather system, the game shoreline, audio, traversal, a world coordinate classifier or device acceptance.

![Rain-only and rain-plus-gust trace contact study](cpu-weather.png)

The comparison shows the exact recorded count and position of streaks and rings at tick 72, during equal rain input. It is a **CPU visualization** using the two pinned water textures and CPU-projected, producer-exact foliage geometry/weights. The chart uses native-reported input and smoothed gust. It is not a Godot framebuffer.

## Behavior

- All tests run at 60 fixed ticks/s. Separate integer rain and gust targets span 0–10000. The no-overshoot wind filter closes roughly 10.5% of the remaining gap each step, with rise/fall caps of 560/720 basis points per tick. Maximum horizontal visual drift is 1.55 m/s along the pinned plant shader's direction. Dry wind drives foliage amplitude but emits no streak or ring. Rain-only falls vertically and does not sway foliage. 
- The maximum rate is 54 requested streaks/s. Integer emission credit bounds it to no more than one request each tick. Drops are migrated from stable co-prime spawn positions. Nearby candidates use GodotPhysics3D segment raycasts only near the toy pad, with no ray sent after the per-tick cap. The exact collider distinguishes rectangular clay from the mesh disk. Clay does not generate rings. The inner mask suppresses a ring near the disk's edge, and an occupied 0.44 m puddle cell ignores another ring request without extending the first cue.
- A ring is three fixed artwork radii (0.066 / 0.132 / 0.216 m) selected at 8-tick intervals, each less opaque than the last. It retires after 24 ticks. This is a bounded effect flipbook; it does not implement J2's ripple class, propagation arithmetic or stock weather inputs. The opaque puddle shader samples the exact ripple/foam textures and damps/blends with integer accumulating wetness. Wetness is an authored display fraction, not a measured material or precipitation value.
- Effects Off clears pool slots, gust, wetness and emission credit immediately and accepts no invisible catch-up work. The effect clock continues globally; resuming opens a fresh rate budget without replaying a burst. Positions and counters use explicit simulation ticks, not time of day or wall clock.
- Budgets: **24 streak slots**, **12 ring slots**, **4 ray queries/tick**, one emission request/tick, two preallocated MultiMesh cue batches. Fixed mesh upper bounds are 48 rain triangles and 432 ring triangles; three instances of the 64-triangle sage model are separate. No shadow pass on these cues. These are design counts, not measured draw calls, FPS, bandwidth or device battery usage.

## Verified

| Fixture | Spawned | Puddle contacts | Clay contacts | Ring cues | Peak drops / rings |
|---|---:|---:|---:|---:|---|
| Wind only | 0 | 0 | 0 | 0 | 0 / 0 |
| Rain only | 162 | 102 | 60 | 67 | 18 / 12 |
| Rain + gust | 162 | 95 | 67 | 65 | 18 / 12 |
| Temporarily off mid-storm | 151 | 82 | 53 | 58 | 18 / 12 |

Both ordinary rainy cases capped ray queries at three in any measured tick. All ordinary runs drained their remaining states; one full-ring admission was dropped in each of rain-only and rain-plus-gust. The mid-storm toggle cleared 16 active streaks and 10 active rings rather than treating them as contacts. Separate forced controls filled the 24 streak slots, rejected another 16, then admitted four out of 24 simultaneous near-ground queries. Another forced check filled all 12 ring slots, refused extra or unsafe positions, and confirmed clearing and slot reuse. The injected overload differs from the ordinary scheduled rates.

Two fresh **Godot 4.6.3.stable.official.7d41c59c4** headless process runs matched every trace byte. Tests exercised the entry scene, exact resource loading, native contact heights, draw-prefix counts, uniform readback, gust transitions, ID/rate/bounds, dry/off controls, retirement and overload. Six independent Python tests reconstruct the integer filter, spatial pulse cells and lifecycle from the trace and inject seven incorrect records. The CPU image exhibited 1,307 changed cue pixels in rain-only and 1,065 in combined, and zero with hard-off. This headless environment has the dummy video adapter: actual GPU output, performance, phone behavior and stock integration remain unverified.

## Pinned reuse and replay

J3-004 water preview material plus its original two textures at `486bb208b3a8e2cb48b2c130e698656b8b3276f4`; J3-122 phase and wind shader at `03966c6010b0c90b83cb1a0d2aeab90b71ecaa4f`; J3-010 original sage far glTF at `c5ed58ebd8a3decc7a4949d0f76bb4a07e9ae454`. The seven pinned blobs are verified by SHA-256 and used only in a new disposable project. There are no duplicate source assets staged here, no dependency on J2 code, and no changes to stock or the frozen shoreline bundle.

Use Python 3.11+, Git with the three commit objects already local, and the pinned Godot Linux x86-64 binary. The fixture runner does not fetch or install anything:

```sh
P=prototypes/jarvis3/j3-123-rain-and-wind-cues
T=tests/jarvis3/j3-123-rain-and-wind-cues
G=/path/to/local/repository/.git
GODOT=/path/to/Godot_v4.6.3-stable_linux.x86_64

python3 -BO "$T/run.py" --git-dir "$G" --godot "$GODOT"
python3 -BO "$T/test_replay.py"
python3 -B "$T/preview.py" --git-dir "$G"    # optional Pillow 13.0 / NumPy 2.3.5
python3 -B "$P/prepare.py" --git-dir "$G" --godot "$GODOT" --destination /tmp/orom-rain-cues
"$GODOT" --path /tmp/orom-rain-cues         # desktop graphics needed for the exhibit
```

Exhibit controls: **0** off, **1** dry wind, **2** rain only, **3** combined, **Space** pause, **R** replay. Without input it runs a preset weather sequence. Omitting `--godot` from the runner verifies stored provenance and receipt bytes only.
