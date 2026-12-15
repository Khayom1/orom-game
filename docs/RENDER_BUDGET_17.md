# Automatic mobile render budget — source17 candidate

Status: implemented; pure Godot policy checks passed. Actual large-surface Mobile images, full-scene cost, Android and physical Galaxy A35 acceptance remain pending. This document is not a performance or visual-quality acceptance.

## Product change

Automatic Efficient and Balanced presets bound the 3D pixel workload using the actual output Window size. Efficient stays within a540-pixel short edge and1200-pixel long edge; Balanced stays within720 and1600. Both retain their previous maximum scale (0.68/0.85) on smaller outputs. High keeps its1.0 maximum. Disabling adaptation retains the original manual preset scale. Native2D UI, game content, shader features, physical simulation and weather are unchanged.

At an example2340×1080 output, automatic Balanced changes its ceiling from1989×918 to1560×720 estimated3D pixels. This is a38.49% smaller pixel count, a declared image-detail tradeoff; it is not a measured speedup or a claim about the owner's selected display mode. The root output remains2340×1080. At the existing1280×720 evidence output, Balanced remains0.85 (1088×612). Portrait uses the same edge budgets.

Changing volume, sensitivity or the frame cap no longer resets the current adaptive scale to the maximum. Explicit quality/adaptation changes still reset intentionally. Surface resize preserves the previous adaptive fraction within valid bounds. Diagnostics label calculated internal3D sizes as estimates, and expose actual output size, ceiling and floor. This must not be represented as an internal GPU allocation readback.

The existing0.60 adaptive floor is clamped down to the selected ceiling when necessary. This prevents an oversized screen from being pushed above its budget by the old floor. No new CPU/GPU bottleneck detector, temporal upscaler or thermal behavior is claimed.

## Actual verification

Official Godot4.6.3 stable7d41c59c4 (binary SHA256 f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3) executed qa/render_budget_test.gd at2026-12-15T16:58:19.679515–16:58:19.983870UTC. Exit0,70/70 native checks,0.304071s, no error lines. The four declared game/policy/fixture/project source hashes were identical before and after. The30s wall bound was not relaxed. Report and launcher receipt are retained in docs/evidence/source17/render-budget-native*.json; their scope is only native policy and integration-source integrity. The report records the exact candidate hashes on parent1a4f06f39e851dfb640b876a29a2769231714b5b, before publication.

The checks cover seven output orientations/resolutions, all three presets, valid ordered bounds, unchanged manual limits, exact720p and2340×1080 budgets, unrelated-setting retention, resize and explicit reset, and zero-sized minimization. They do not prove that the main scene rendered, that Android Window size matches the device framebuffer, that UI touch mapping is correct, or that graphics look acceptable.

## Required acceptance before integration

Render the complete scene through Mobile/Vulkan at a real2340×1080 root output. Compare identical frozen coast/day and village/fog views in ABBA order at the old0.85 and proposed automatic ceiling, retaining all raw warmup and measured intervals. Record actual output images, Window and viewport texture size, camera/climate/content, draw calls/primitives, memory, actual render timers and settings transitions. Inspect native-size screenshots and close crops; this comparison intentionally changes render scale and is a quality/cost experiment, not the unchanged-pixel LR022 capsule A/B. Keep original71914/6fa observers and their strict acceptance untouched. Then verify ordinary play, pause/resize/settings transitions and exact-source Android. Physical A35 frame pacing, heat and subjective detail remain device checks.

## Technical sources

Godot4.6 resolution scaling documentation explains the pixel cost/quality tradeoff, separate2D UI and the fact that scaling helps GPU-bound work but does not repair CPU bottlenecks: https://docs.godotengine.org/en/4.6/tutorials/3d/resolution_scaling.html . Bilinear remains the Mobile-compatible mode; FSR1/2 require Forward+ in that version. Window/content scaling behavior: https://docs.godotengine.org/en/4.6/classes/class_window.html and https://docs.godotengine.org/en/4.6/tutorials/rendering/multiple_resolutions.html . No external service or new asset is used.
