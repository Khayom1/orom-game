# LR022 — actual Mobile cold-run evidence

**Status: both original technical receipts remain REFUSED.** The source16 run
failed its unchanged90-second readiness gate before any measured block. The
standalone capsule run completed its twelve native checks and four60-frame
blocks, then the original Python validator rejected its final audio-state
metadata. No original JSON, log, pixel, assertion or receipt was changed.
There is no paired source16/capsule FPS gain and no Samsung A35 measurement.

## Durable originals

- Archive: `OROM-LR022-Mobile-cold-diagnostic.zip`.
- Size:3,915,046bytes;40members; ZIP CRC verified.
- SHA256: `67b8ff32f7850ab5df381cc5dd39598c5dd35bd4b71b8ca7fba950540087fe2e`.
- Library file: `libfile_0ea4bfd054448191bbe7268f836cfff7`, version0.
- Provider file: `file_0000000031dc8211a3af951b90e0546e`.
- The saved file's byte hash and returned version/file-id attributes were
  independently checked after persistence.

The archive contains the original source16 failure, standalone candidate raw
JSON, four original PNGs, full engine/display logs, source/asset/engine/ICD
receipts, process-memory observations, exact external invocation, coordination
and overlap disclosure, per-member manifest and a diagnostic summary. Shader
cache hashes, sizes and modification timestamps are retained; compiled cache
payloads, application userdata, Xauthority secrets and Git-backed source code
are excluded. Local packaging took0.390seconds at15:54:50UTC.

## Exact scope and chronology

| Evidence | Exact identity / result |
|---|---|
| Gameplay source16 | `1cefb799ad4b6519b02ead0aded31d546c5cdf31` |
| Capsule-only candidate | `b351629552a24459efcce7f8f8c5fee30aa2dad7` |
| Original observer | `609096315a12f36700b4a2782319eacace3e09a8` |
| Original paired controller | `bc4b18d55d313ebf9213032e497ef4494ad263dd` |
| Actual engine | Godot4.6.3, official binary SHA `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3` |
| Actual renderer | Mobile/Vulkan, llvmpipeLLVM19.1.7 software device |
| Viewport |1280×720, scale0.85; estimated3D1088×612 |
| Source16 |115.036seconds, exit1; no measured block |
| Candidate |275.016seconds, native exit0; validator refused |
| Peak observed RSS |source16:1,998,300KiB; candidate:2,268,544KiB |
| Lowest observed host available |source16:3,171,136KiB; candidate:2,831,564KiB |

Source16's long80.655-second turn occurred while the scene was paused with
only terrain/world builders active. It is not an ordinary-game CPU sample.
The coordinator disclosed a separate8.918-second Python validation at
15:40:50–15:40:59UTC, before all measured blocks. Startup shader-cache writes
were observed, but neither those writes nor the capsule change establishes
causality for the different readiness outcomes. Global process isolation was
not independently observable.

The candidate's fogOFF/ON/ON/OFF blocks all rendered213draw calls and
466,738primitives, with actual interval-derived FPS4.8796/3.9526/5.3230/5.5413.
The full raw p50/p95/p99, native viewport timing and every image remain in the
archive. The spread within the same condition prevents a blanket fog-cost or
speedup claim. Static mode freezes scene processing after readiness; it is a
rendering isolation test, not normal AI/audio/persistence CPU performance.
Walking, driving and the2340×1080 scenario were not launched in this attempt.

## Metadata repair remains separate

The corrected observer is Git-preserved at
`54513b04ab2e93916d91df67e1c8e4b888dc5c68`, and the controller pin at
`07065ab8de52108b177b92c37b036ae2b07a5f65`. Schema-v2 records actual live
system snapshots before sampling and before teardown, followed by the separate
post-shutdown state and native retirement timestamps/count. Both live audio
snapshots must be enabled; shutdown must be disabled; completed retirement and
the original native assertions must agree. All sample/readiness limits remain.
Sixty Python checks passed; this revised observer has not yet had a native run.
The original schema-v1 artifacts remain rejected and are not reclassified.

Any future warm-cache experiment must be separately labeled and use hashed,
identical copied seed inputs in fresh consumer directories. It must not copy
save files/settings, mutate the seed, silently seed a declared cold run or
replace these original cold receipts.
