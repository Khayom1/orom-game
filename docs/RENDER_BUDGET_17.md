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

## Prepared full-scene observer and independent controller

The follow-up adds qa/render_budget_capture.gd and tools/render_budget_probe.py, with the exact full-scene2340×1080 contract described above. The original local_render.py wrapper is unchanged; the new tool owns an authenticated2340×1080 Xorg display, pins the official engine/private Vulkan driver and requires a frozen exact Git source/tree plus all prepared input hashes, raw/import MD5, resource dependencies and UID bindings. Default invocation performs only preflight/plan. Explicit execution keeps600 seconds native and660 seconds outer, without fixed FPS, editor, import, export or MovieMaker. Full before/after integrity and all actual PNGs/raw intervals are required even after a native success marker.

The QA also exercises the actual main volume/quality handlers and real root-window resizing. Every measured block records actual frozen process/time state; this deliberately isolates the render-policy quality/cost tradeoff and does not stand in for ordinary walking, AI, persistence or device performance. Both coast/day and village/fog use ABBA old-ceiling/automatic/automatic/old-ceiling order. Each photo keeps24–60 actual draws with12 identical tail comparisons inside90 seconds. Each measured block retains24 further warm draws and60 original wall intervals, with no frame removed.

At2026-12-15T17:13:32.807190–17:13:38.075642UTC the controller's74 synthetic/adversarial Python checks passed (4.943 seconds unittest,5.269 outer). These include real bounded libzstd decoding, ordered multi-destination MD5, wrong/incomplete source/cache/UID fixtures, altered PNGs/convergence/raw intervals/frozen-state data, errors after a success marker, and final source/PNG mutation revoking an otherwise accepted packet. Exact tested tool/test hashes and raw-log hash are in docs/evidence/source17/render-budget-probe-fixtures.json. The actual full-scene capture and its GDScript parsing have not executed yet. No native/art/performance conclusion follows from these fixtures.

## First actual prepared-input refusal and parser correction

The first engine-free full-view preflight on4e6ad5510a516a1167be17b791d769fc11ed5b1b refused with `Invalid import sidecar` before starting any engine. Its original false receipt is preserved separately. The actual `rock_rock_07_arm_1k.jpg.import` has a legal multiline `generator_parameters` Dictionary in addition to metadata; the initial ConfigParser adapter handled only metadata and subresources. No raw asset, sidecar, import cache, or donor needed alteration.

The corrected adapter reads only the three known dictionary fields with balanced braces/brackets and quoted-string handling, retaining their keys for duplicate detection. Unknown multiline fields, unclosed/mismatched delimiters, trailing assignments and duplicate keys still fail closed. Every original sidecar byte remains covered by the prepared inventory and raw/destination MD5 checks. Error reports now identify the sidecar path.

The full focused suite then passed81/81 Python tests in5.457 seconds. All274 actual unchanged import sidecars parsed; the complete read-only prepared snapshot independently accepted1,260 inputs,395 native binary headers/dependency tables, and274 raw/destination MD5 bindings. This is still preflight evidence only. The full scene, image quality and run costs remain untested.

Independent source review checked the2340×1080 display, GDScript expressions/API usage, exact resize outcomes, image formats and native/controller schema. It identified four initial handler/resize assertions whose failures would unnecessarily continue through the expensive pairs. Those checks now finish immediately on failure, preserving their names, conditions, thresholds and final false report. No native parse/result is inferred from this source review.

## Actual first Mobile attempt: reported size is not pixel readback

Source720b80d22efd812ba5264b9645bf05ece36df421 ran through the official Mobile/Vulkan engine from2026-12-15T17:30:21.579988 to17:31:52.776118UTC,91.196103 seconds. It exited1 at the initial output assertion: Window2340×1080, reported ViewportTexture3510×1620, logicalUI1560×720. No ABBA block or gameplay-performance result was collected. Both engine and owned display were reaped, and source,1,260preparedinputs and backend remained unchanged. The original false report and launcher proof are retained, without relabeling this attempt as a pass.

Independent inspection of exact Godot4.6.3 source identifies an observation problem: `ViewportTexture::get_size()` multiplies the Window's internal size by its canvas stretch again, while `get_image()` reads the actual RenderingServer texture. `Window::_update_viewport_size()` uses screen_size as final_size in CanvasItems mode. Primary sources: viewport.cpp Gitblob996d44455b3a9d1257939d6b0da061dc29d5ab05 and window.cpp Gitblobc8e2f057208bc40f3ddad992a3361d9e49ff43f6 at https://github.com/godotengine/godot/tree/4.6.3-stable/scene/main ; upstream issue https://github.com/godotengine/godot/issues/110922 reports this API discrepancy. This is source analysis, not proof that the actual GPU output is3510×1620 or that the owner's phone has extra allocations.

The corrected observer records Window, actualImage dimensions, reportedViewportTexture size, logicalUI, stretch and content mode independently for each of three sizes. It requires the actualImage to remain exactly2340×1080,1280×720,2340×1080; it never converts, crops or resizes a captured image. The independent verifier checks those values and the pinned engine's separate reported-size semantics, and still validates all eight original full-scenePNG dimensions and raw-pixel hashes. Production rendering/settings code is unchanged by this QA correction.

The updated86-test Python suite passed in5.370 seconds, including rejection of a stretched proxy substituted for actual pixels, omitted resize, stale restored image, false stretch and changed UI mode. The standalone three-readback diagnostic and corrected full-scene replay still require actual execution.

The independent standalone Mobile/Vulkan diagnostic subsequently executed once, ending its native child2026-12-15T17:39:30.670565UTC with cleanup released17:39:31.037169, exit0:4.810seconds native/5.523seconds controller. Its original2340×1080 PNGs read back2340×1080 even while the texture API reported3510×1620; the intermediate1280×720 stage reported/read back1280×720. Both large stages observed logicalUI1560×720 and stretch1.5. All three unconvertedPNG pixel hashes, officialbackend/source hashes and owned child/display cleanup passed. This establishes an API-reporting discrepancy in this configuration, not an oversized composited framebuffer. The auxiliary diagnostic is not a game-quality or FPS result. Its original failure-informed full-scene correction still needs its separate600-second experiment.


## Second actual Mobile attempt and resource-aware follow-up

Exact source ef3d9072628fb9f20a13490dcf95e67ca0cc2f5a ran once from
2026-12-15T17:47:20.367670 to17:48:47.353809UTC. The native child ended
with signal9 (-9) after86.985seconds; owned child/display cleanup finished
17:48:51.597579UTC. Four actual assertions passed: Mobile Vulkan, actual
2340×1080 output readback, volume preserving0.62, and explicit quality
restoring2/3. The process stopped before the small-window check. There is
no final report, ABBA timing block, or image-quality acceptance for this run.
The original false launcher proof, launch metadata, engine log and
post-failure memory observation are preserved in docs/evidence/source17
under render-budget-native02. Source/prepared/backend integrity passed.

The cause of signal9 is not established. Kernel OOM logs were inaccessible
and cgroup memory counters unavailable; the old controller did not capture
pre/during memory. A later separate texture reimport also ended with signal9.
Neither event is relabeled as an OOM diagnosis, a game crash fix, or success.
The read-only workspace and shared tmpfs resource limits remain explicit.

The QA-only follow-up retires four actual draws between rapid setup target
changes. It keeps every assertion, all three Window/readback sizes,24 warm
draws and60 measured intervals per block, eight original photos, and the
original600/660-second bounds. Progress is written atomically to a separate
file with phase progress_only and accepted false; it is never substituted
for the final render-budget-render.json. File I/O occurs between checks and
blocks, outside measured intervals. This is a conservative setup change
whose benefit has not yet been measured. No engine-thread setting, gameplay
source, renderer backend, ABBA condition, or production policy is changed.

The controller persists the actual launched PID immediately and samples
only its child VmRSS/VmHWM/Threads and guest MemAvailable/Shmem counters at
approximately100ms intervals. Missing/malformed fields remain diagnostics.
Parent RUSAGE_CHILDREN maxima include display/preflight children and are
reported as such, never subtracted or attributed to a kernel kill. Completed
progress and any temporary progress file are retained even after failure.
Seven new counter-parsing/error tests plus all86 original tests passed:
93/93 in4.339seconds. These tests are synthetic controller checks. The new
QA still requires source-frozen GDScript/native execution and the complete
visual/performance gate before production integration.

Independent failure-path review then identified and corrected missing-memory
peaks being summarized as zero, evidence-write failure bypassing authority
cleanup, and an unchecked partial progress write replacing the previous
receipt. Missing peaks now remain null. Owned child/display/auth release
is attempted independently before diagnostic writes; cleanup failures reject
acceptance. Progress flush errors leave the prior receipt untouched. Four
additional negative tests exercise these paths; all97 Python tests passed.
The actual native capture remains pending.
