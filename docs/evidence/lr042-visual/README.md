# LR-042 · What changed at the coast?

This is a **source comparison, not a release pass**. No camera range reduction was found in this slice. Automatic Balanced uses fewer 3D pixels at large window sizes and the new dawn sky blends more strongly into fog. Neither observation measures traversable area. No runtime files, budgets, shaders, APKs or signing settings changed here.

| Fresh Main, 2340 × 1080 test window | [Source16](source16.json) | [Review candidate](candidate.json) |
|---|---|---|
| Exact commit | `1cefb799ad4b6519b02ead0aded31d546c5cdf31` | `6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21` |
| Startup and settled camera | Matched poses, 65° FOV, 0.075–640 m | Same as reference |
| Automatic Balanced (default) | 0.85, estimated 1989 × 918 | 0.66667, estimated 1560 × 720 |
| Manual Balanced / High | 0.85 / 1 | 0.85 / 1 |
| Automatic Balanced at 1280 × 720 | 0.85 | 0.85 |
| Horizon / zenith blend weight, 08:12 at start | 0.007689 / 0 | 0.480603 / 0.480603 |
| After 6 foreground seconds | 0.001984 / 0 | 0.155499 / 0.155499 |
| After 12 foreground seconds | 0 / 0 | 0 / 0 |

The camera settles to the same pose on both sources; it does move relative to the initial pose. Geometry fog density matched in all eight samples. Shader blend weights are **not framebuffer pixels**. The old include scales mist by `1-smoothstep(0,0.63,abs(ray.y))`; the candidate reads the shared sky/water alpha for a 1200 m weather path. Checks on sampled inputs agree with `1-exp(-1200*(0.071*mist+0.012*rain))` within 0.000001. A global revert risks reintroducing the [ridge/terrain fog mismatch](../../WEATHER_FOG_CONTINUITY.md). The [automatic cap](../../RENDER_BUDGET_17.md) reduces estimated 3D pixels by 38.49%, not a measured FPS gain. Manual Balanced is a matched-scale comparison control, not a recommendation to disable adaptation on phones.

## Reproduce

Run on two isolated clean working trees at the commits above with the same [observer](../../../qa/lr042_visual.gd) copied into each ignored `build/` directory. Use fresh writable user profiles. Prepare each source with its own raw inputs, Godot import, configured reimport and settlement bake, as in its Android workflow. The candidate reused prepared inputs from the identical tracked tree `33e2263ced32985c9b7975277c0be6fd22a8a8fc`. Source16 imported afresh and baked all 48 settlement meshes. No signed app or player save is needed.

```sh
godot --headless --audio-driver Dummy --path . --script res://build/lr042_visual.gd
```

Godot 4.6.3 official Linux x86_64. Require a clean log, exit 0, `LR042_VISUAL_OBSERVATION []` and an empty errors list in `build/lr042_visual.json`. Inspection disables existing saves/settings and live sound. The observer reads the real Main synchronously before the first process tick, suspends Main's process and allows 12 physics/process pairs to settle the scene. Later weather rows are explicit climate samples at that camera, **not** a timed playthrough. Fresh native reports contain source SHA-256s checked against each commit. An earlier no-settling attempt logged a PagedAllocator teardown error on source16 and was rejected; the supplied observer settles, shuts down streaming and drains queued frames on both sources. Both retained logs were clean.

SHA-256:

- Observer: `bb1612fd8aa27208f31851a737c8c939974c5764857eb93badf8ac431d0e8c0e`
- Source16 raw report: `af423fff45cae4a2a67723145f866007694651426c8a21511599d7bfc70402d5`
- Candidate raw report: `f07f3729e3374b5b4b9b4eee6f53a8e7af0c5ac6f4ef83e5369849e22fae75ac`

## Separate rendered control, not a source16 versus candidate capture

[Archived run 49696076277](https://github.com/Khayom1/orom-game/actions/runs/49696076277/artifacts/16952808898), commit `a5e0f32a0eb00b1bceb69df84348c9b1e31fe880`, ZIP SHA-256 `5c3951e58ca8f174abb976b2ff862f2f75a545ee82fc25b380d8234413bb03e0`. **Overall result false**: scene readiness and all eight blocks were not achieved. Only four frozen daylight coast blocks completed on Godot Mobile/Vulkan llvmpipe. Staged camera far 850 m; main and budget hashes match the candidate, atmosphere and sky/water hashes do not.

The 2340 × 1080 original PNGs repeat byte-identically A/B/B/A, with 60 intervals per block, 109 draws and 161119 primitives throughout. A = previous ceiling, B = automatic. PNG SHA-256s:

- A: `45cbbed7733b9bb1dfb44414c07db6915c302ec72035d9d59a9da4f98ec5caec`
- B: `86f652a2706625c06b646b47c2c0ca790e6653c7f424191c00f8cfca4da03b5e`

Mean absolute difference was 1.1834/255 per RGB channel. Average adjacent-pixel contrast (mean RGB per pixel, then average horizontal and vertical mean absolute first differences with equal weight) changed from 2.02094 to 1.68287. This confirms a sampling trade-off in that static view only, not a 16.7% subjective quality loss or phone timing evidence.

**Open gate:** a private local X11 display could not open its listeners. Matched source16/candidate Mobile raster captures of normal startup, dawn, clear coast, village and adverse weather are still needed, including the same view at manual Balanced to separate scale from atmosphere. Compare real Galaxy A35 frame pacing and thermal behavior before changing either policy or accepting the candidate.
