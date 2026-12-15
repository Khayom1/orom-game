# OROM 0.5 — short local rendering measurements

## Village extension measurement scope

The later inland extension adds three houses, a teahouse, six residents and two
shared-mesh physical cars. Final `qa/profile_route.gd` retains coast, phone-home
and phone-camera and adds village-street and village-home. Its exact-source
CI profile is authoritative for that checkout. All software renderer timings
remain separate from Galaxy A35 performance.

An identical-camera local Compatibility fixture measured household furniture
and distant-car shadow culling: front579→469 draw calls, interior310→220,
bedroom132→132, teahouse221→166, night479→479. These are actual frame passes,
not stored material-surface counts or FPS gains. Near details and physical
collisions remained, and captured images were inspected. See `SETTLEMENT_05.md`.

Earlier tables below are historical measurements, not the final village result.
Recovery reimport used the production texture configuration; the historical0.4
import/cache state was different. Reported video-memory changes cannot be
presented as a controlled optimization gain. Same-engine, short shared-host
comparisons are useful workload observations, not physical-device predictions.

Both coast samples use Godot4.5.1, OpenGL Compatibility, Mesa llvmpipe, 1280×720, Balanced, scale0.85 and adaptive resolution disabled. These are short sequential samples on a shared CPU. They are not A35 or Android measurements, controlled benchmark trials, GPU time, battery or thermal measurements.

The0.4 checkout is exactly `200f89d7a3a46e84c674d93ce3d2e8aedd45a401`. The0.5 candidate includes the shared-object module and corrected moving cabin/phone grip. The profiling session records the actual 232 runtime/source-asset/harness Git blob IDs and SHA256 values in `profile-source.json`; delivery verifies those bytes against its final source commit.

Each view warms up for18 rendered frames and samples60 subsequent real wall-clock frame intervals. The values below are observations, not a guarantee or a causal attribution of any speed difference.

| Sample | Mean FPS | Frame p50 / p95 (ms) | Median draws | Median primitives | Engine static MiB | Reported render MiB |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| 0.4 coast | 5.59 | 170.4 / 267.0 | 105 | 280605 | 129.39 | 262.05 |
| 0.5 coast | 5.89 | 156.6 / 260.9 | 105 | 280605 | 141.60 | 257.98 |
| 0.5 phone-home | 8.54 | 106.1 / 178.4 | 122 | 231421 | 141.92 | 257.91 |
| 0.5 phone-camera | 7.46 | 130.4 / 163.7 | 125 | 343327 | 142.65 | 258.00 |

The comparable coast view retains105draws while adding the new systems. Observed static engine allocation rises by about12.2MiB; reported render memory is about4.1MiB lower after removing unused panorama loads. These counters do not establish total process RAM or physical device memory residency. More runtime functionality has a real memory cost.

Phone Camera performs a second world render and JPEG readback when capturing. Its scene cost must be measured on the target phone; this software-rendered sample is visibly slower than the phone home screen. Viewports turn off while pocketed. The world camera and UI use bounded360×640 and480×1000 render targets respectively.

Networking work is bounded independently: host snapshot collection10Hz; observed full world10760raw bytes compressed to2409bytes, with reliable fragmentation when over1100bytes. That is approximately24KB/s per recipient before headers at10Hz, a calculation from the observed packet size. PCM calls add their own traffic. No physical Wi-Fi latency result is inferred.

Current mobile budgets include car imported mesh LOD and distance culling; nearby-only foot IK; AI/animation distance updates; MultiMesh vegetation; limited local water/grass interaction fields; bounded gallery/thumbnail caches; and disabled inactive phone viewports. A35 Balanced30FPS remains the engineering target, not an achieved hardware measurement.

CI may attach another profile from Mesa Mobile/Vulkan. Keep its renderer/host identity with the data; do not mix its values with these OpenGL samples as a single before/after benchmark. See [validation boundaries](VALIDATION_05.md).
