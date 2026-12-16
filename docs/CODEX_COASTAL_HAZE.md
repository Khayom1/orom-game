# Coastal haze and source16 rollback

This branch integrates the shared sky/lake weather work from [c4967a7](https://github.com/Khayom1/orom-game/commit/c4967a7) and [7130145](https://github.com/Khayom1/orom-game/commit/7130145) onto PR #2's signed source. The runtime uses the terrain fog color and added weather extinction for the sky, distant reflected horizon and finite lake. Mist and rain use 8 m and 24 m effective layer heights to keep visible cloud structure above the obscured horizon. The shader skips sky lighting when weather opacity rounds to 1.0. The controls, geometry, saves and physical water calculations are outside this patch.

Candidate source `607519fc29569a3ac2260eae98d933d3c6c0386a`.

## Signed baseline

- Source `1cefb799ad4b6519b02ead0aded31d546c5cdf31`, version 0.5.0, code16, development-signed Android ARM64. [Original successful Actions run 49544759209](https://github.com/Khayom1/orom-game/actions/runs/49544759209).
- Original APK `6500525412914af9fd29e523c77872142275a533bb189ab1bf9e364b8596239f` SHA-256. Original Actions artifact ZIP `2427cf210f631a6aaf849857d2b82194cc6ca8be101bd0771206aad5dc36576e` SHA-256. Both were downloaded and checked.
- Android Apksig independently verified v2 and v3 with a single signer. Certificate SHA-256 `f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162`. The original export uses Godot 4.6.3, the ARM64 preset, and the development-signer continuity check in its workflow.
- The original APK archive and its Git source provide the rollback point. The APK's hash, signature and source are independently reproducible. Physical installation and upgrade remain separate gates.
- Original native evidence archive `fb253ab2b21290ba7c61487cc911cd1c9353cc7a652625b347307bf1e7f602a9` SHA-256 was downloaded and checked. The coastal exterior, driving cabin and village captures show the baseline car's faceted mirrors and trim, the existing hand-to-wheel pose, and the village's repeated roof and façade forms. These views establish comparisons for later asset work. [Original capture archive](https://github.com/Khayom1/orom-game/actions/runs/49544759209/artifacts/16887162531).

## Comparison

| Condition | Signed source16 | Candidate |
| --- | --- | --- |
| Fog at 05:40 | [Original PNG](evidence/codex-coastal-haze/source16-fog.png) | [Candidate PNG](evidence/codex-coastal-haze/candidate-fog.png) |
| Rain at 12:32 | [Original PNG](evidence/codex-coastal-haze/source16-rain.png) | [Candidate PNG](evidence/codex-coastal-haze/candidate-rain.png) |

The playable Main scene was rendered in official Godot 4.6.3 Mobile/Vulkan at 640 × 360 on Linux llvmpipe. The camera used the third-person coast view. The observer clock staged four weather states while the camera and simulation were held for comparison. The rain capture preserves cloud structure and reduces the dark ridge band where the world meets the lake. The dawn fog obscures the lower horizon while clouds remain visible overhead. In dry day and night captures, all pixels in the top 120 rows and bottom 40 rows matched exactly. Independent animated entities caused differences elsewhere in the frame.

The initial full-height haze made the sky too flat in fog and rain. That iteration was rendered and replaced with the height-dependent path before the final comparison. The opaque early return kept the top 120 rows identical to the height-dependent iteration in all four cases.

| Condition | Source16 p50 / p95 (ms) | Candidate p50 / p95 (ms) |
| --- | ---: | ---: |
| Clear | 69.64 / 77.73 | 77.69 / 92.94 |
| Night | 49.97 / 56.29 | 57.34 / 71.48 |
| Fog | 44.09 / 54.14 | 53.80 / 67.25 |
| Rain | 59.64 / 70.45 | 62.47 / 72.48 |

These are twelve wall-clock draw intervals per condition in one observer process per source. Candidate intervals were longer in this run. Software Vulkan converted unsupported ETC2 textures, and this was a paused scene without the ordinary audio or autosave load. The timing is insufficient for a Galaxy A35 FPS claim or a causal GPU cost measurement. [Original intervals](evidence/codex-coastal-haze/source16-frames.json) · [Candidate intervals](evidence/codex-coastal-haze/candidate-frames.json) · [PNG hashes](evidence/codex-coastal-haze/IMAGE-SHA256SUMS).

## Replay

Run `qa/coastal_haze_capture.gd` with Godot 4.6.3 and a real Mobile/Vulkan display once the normal asset preparation has completed. Pass an existing output directory after `--`. Use the same script for both revisions.

The original prepared-assets Actions download returned 404. The backup is listed in [the original preservation receipt](https://github.com/Khayom1/orom-game/pull/2#issuecomment-7746516451) with SHA-256 `0a13ed9a6eaf72315304651e35d706911adf40b76fd0b91312968ee3e71fef79`. The current conversion host serves Rocketbox animation bytes that fail the source16 length and hash pins. Recover the exact backup and verify its digest before running the normal source import and APK acceptance workflow.

For this local replay, the original APK's `assets/` entries were copied byte-for-byte to a desktop ZIP pack with that prefix removed. The candidate pack replaces the two shader resources and replaces `game/atmosphere.gdc` plus its remap with this branch's `game/atmosphere.gd`. The remaining 765 runtime resources are byte-identical to the signed baseline pack. Use `godot --main-pack <desktop-pack.zip> --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --resolution 640x360 --script <absolute-path-to-qa/coastal_haze_capture.gd> -- <absolute-output-directory>`. [Exact overlay and script hashes](evidence/codex-coastal-haze/desktop-pack-proof.json).

## Regression

The final desktop pack passed the Main input/water smoke, 45 integrated product checks, 35 swimming checks, 9 parking checks and 35 village-life fixture checks. The first integrated observer could not write its report under the desktop pack's resource directory. The final runs used copies of the existing observers with only the report directory changed to an absolute writable path. The Python suite ran 224 tests with 220 passes and 4 skips, and the five asset manifest checks passed. [Regression summary](evidence/codex-coastal-haze/regression-summary.json).

## Integration limits

JARVIS 3's final handoff confirms stop and zero active workers. The owner confirmed JARVIS 2 stopped and that no final J2 handoff was written. The J2 readiness index and source branches preserve the available work. Published refs, commit metadata, PR metadata and source16 file paths were inventoried. Individual prototype and history reviews remain incomplete.

The next acceptance gates are the realistic human, vehicle, house and landscape exemplars, the authoritative fleet and household integration, the full source import, and stable 30 FPS in the fog/village route on physical Galaxy A35. Keep the original code16 APK available for rollback. LR-085 governs any consolidated APK build and separate release action.
