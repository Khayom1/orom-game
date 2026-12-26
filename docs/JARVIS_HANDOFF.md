## Code37 traffic and integration checkpoint — 26 December 2026

Continue on `jarvis/code37-review`. This entry supersedes the older source-only instruction below for this delivery. The owner authorized a signed ARM64 release after validation. Code36 remains the only published APK. The review preset already specifies versionCode 37, versionName 0.5.8 and the original package. No device FPS or APK correspondence has been established for Code37.

- Started from remote `f1a9eba577f87b2fd56f91b2f83339d303c90b25`. Runtime and tested Android preset pack are from `cb154df1f023d126f0fe184e52ce249d0771dfa6`. Subsequent fixture and documentation changes are outside the exported game.
- `3f8a867` interpolates the delayed trip's station back to elapsed time on Solo and Friends host unload. Reproduced a 3.875 m jump, then measured 0.000000 m maximum error in 14 immediate reloads on a 4 m sampled track. Equal-distance host selections changed from [3,2] and [3,1] to [3,1] in both insertion orders. No packet format change.
- The timetable skips expired and future departure groups while accounting for delays and supplemental departures. 12,000 comparisons against a full scan passed. A separate 4,000-case comparison with the original script also matched. Two before/after passes of 4,000 Solo calls each on a synthetic 7.2 km track yielded p50 268/266 → 140/142 µs, p95 614/578 → 397/363 µs, p99 1086/1002 → 913/657 µs. Shared CPU, isolated dispatch only.
- `5a4eff2` restores Python test discovery and uses the actual P→D control in the seat and exit regressions. `5f6e9fa` prepares pinned WebRTC before both CI imports and fetches the historical steering reference. `cb154df` serializes BMW loading on the headless dummy renderer after an intermittent RID allocation error during the seated phone test. Rerun clean, no Android loading change. Ultra recovery now tests the Code37 choice-preservation contract and checks original car IDs in the expanded fleet.
- Godot 4.6.3 stable on Linux. Successfully ran `python tools/fetch_character.py`, `python tools/prepare_orom_webrtc_native.py`, editor import and `python tools/refresh_district_export.py --check` (785 entries). No substitute characters. Android preset PCK SHA-256 `c9b976fbf0f74050d3ddef9345fdcca283baf2f5a9e5b12eea352923dd3a606f`, verified with `tools/verify_district_pck.sh`. Dependencies 200/200, world stress 10/10, 27/27 native sign contacts, zero idle streamed node additions/removals. Standalone PCK has the expected missing Linux WebRTC library warning. This is an unsigned resource pack.
- Native checks passed for timetable 5/5, seat/driver/brake 102/102, three-model range and ignition controls 69/69, alternate exit (5.94 m drive, front doors blocked, rear exit, 2.46 m grounded walk), suspension/tyres 36/36, LAN unit 49/49, microphone lifecycle, vehicle and phone mixer, phone lifecycle 24/24, phone memory lifecycle 33/33 and seated phone 58/58. Use real time for mixer tests. Ultra Android-profile checks 38/38 and reflection policy 22/22. No changes to shipped art, shaders, graphics settings or collision geometry.

### Comparison and remaining gates

On Linux Vulkan Mobile llvmpipe (LLVM 19.1.7), run the same [fixture](../qa/world_traffic/corolla_frame_sample.gd) from outside the project against each checkout with `--path` and `--script`, no fixed FPS. The isolated near Corolla under one light at 1280×720 scale 1.0, MSAA 4×, 16× filtering and LOD threshold 0.65 produced byte-identical PNGs (SHA-256 `60ac8a1f3272283613113d93340b08f1f22976dda2e1a2e5bcd1c704cf6a76cd`). Each pass had 20 warm-up frames then 100 sampled frames.

| Runtime | FPS | p50 / p95 / p99 ms | Godot static bytes at end | Median draws / primitives | Frames over 33.33 ms |
|---|---:|---|---:|---|---:|
| f1a9eba | 4.241 | 230.627 / 287.521 / 331.341 | 44,615,519 | 18 / 244,627 | 100 |
| cb154df | 4.243 | 226.286 / 290.945 / 378.766 | 44,644,698 | 18 / 244,627 | 100 |

No measured rendering improvement. The p99 was worse in this pair. Full district comparison was inconclusive. The changed build remained at spawn_view with zero reported presentations when the 420 s software-rendering timeout expired. The baseline harness did not complete mounting. Physical Galaxy A35 performance, device startup, longer memory soak, two-device voice and multiplayer passenger behavior remain unverified.

[Actions run 51877349247](https://github.com/Khayom1/orom-game/actions/runs/51877349247) on 3f8a867 failed at asset regressions and soak import before signing. Detailed remote logs were inaccessible. Later workflow changes have local validation only. Local `python -m unittest discover -s tests -v` reached 731 tests, five failures, one setup error and one skip. The same issues reproduced on the starting runtime in the four affected suites. No historical assertion was bypassed. The only listed signing cache belongs to `feature/orom-sarband`, outside review-branch cache scope. Preserve the certificate below. Never generate a replacement key.

**Next task** Reconstruct the exact Source16 player GLB expected by `tools/hand_quality_analyze.py` in a separate fixture directory and verify the pinned digest. Isolate the historical cabin, weather/water and steering-camera comparisons against their intended revisions while retaining current gameplay checks. Re-run both Actions jobs on the review SHA, resolve the cold-start presentation stall on a real GPU and restore authorized access to the existing signing identity through the maintainer's process. Check version availability again before export. Verify embedded SHA, package, ABI and certificate before release.

---

# OROM / engineering handoff — 25 December 2026

**Current authoritative review branch:** [`jarvis/code37-review`](https://github.com/Khayom1/orom-game/tree/jarvis/code37-review). Do not continue the old Godot branches or Unreal experiment by mistake. Pull this branch before editing. Latest Android release remains Code36; review source is Code37, not a published APK. Owner requests source-only improvements until explicit APK approval. Do not trigger Android export/signing or version/name/package changes without that approval. No paid downloads or services.

## Reproduce on a different computer or assistant

```sh
git clone --single-branch --branch jarvis/code37-review https://github.com/Khayom1/orom-game.git
cd orom-game
git rev-parse HEAD
# Godot 4.6.3 stable (pinned project version), Python 3 with NumPy and Pillow,
# Node.js, Blender, FFmpeg. Android SDK 35 only when APK approval is given.
python tools/fetch_character.py
# For other missing pinned assets, see README and the official .github/workflows/android.yml preparation steps.
godot --headless --path . --editor --import
python tools/refresh_district_export.py --check
```

The cloud workspace was reset overnight; the initial checkout was restored directly from GitHub on Dec 25. As of this recovery the source contains all 772 selected resources except three generated character GLBs (`assets/characters/{player,player_arms,kamol}.glb`); preserve their resource-list entries. The character source script verifies pinned hashes; direct ch-bas.github.io access was blocked by environment policy. The animation release fallback was accessible, but the remaining body preparation was not completed. Do not use approximate/test-only character rigs or silently remove characters. Desktop WebRTC `.gdextension` library was also absent in the recovered environment, while Android assets are separate. Do not interpret these known baseline warnings as successful full integration or actual device testing.

## Source checkpoint / actual verified improvements

- Previous graphical source baseline: `e859978160a0c952331e5298f74da489f4303479`. 170 highway lamps, sourced vegetation, compact cylinder tree collisions, fixed 17:00, existing roads and seats unchanged.
- `dfb2d73cf4e58ee404a0a26f475b3b43589ba7e4`: indexed household dispatch; 5,206 reference parity cases, unchanged candidates. Independent median isolated CPU reduction 76–82%.
- `b1457e142147bdcd3748c8f27812ab635b430ab7`: tighter pedestrian road-edge bins; 60,717 actual edge probes, zero mismatches, candidate checks 238,782→123,937; isolated timing improved. Native Solo resident arrivals 13/13, LAN-unit 49/49, resident presentation 9/9, screen/collision membership 8,008 checks. No physical-device FPS result.
- `fedc4036b3c046a212e54a10d128c121e6e2bc3e`: 617 source residential doors in mapped homes (247 Panj, 190 Yozgand, 180 west); 61 rebaked near pages; 1,514 native checks in independent worker. Preserved collision, geometry bounds, glazing and original placements. Door close and far matched native draw count unchanged.
- `5cfb68cb9d94445b988b949cb7b4d085a3f9b83b`: source flowering shrub, five interactive cargo sites, calibrated dry-road optical shader. 13,218/13,218 corridor planting checks (834 shrubs and 5,773 grass), source shrub 2,883/2,883. Cargo native placement/hull 58/58, stock walk/contact 14/14. Three matched 1280x720 native road views had same geometry and draw count, visible afternoon sheen; not an A35 frame-rate measurement.
- This handoff's source includes market delivery IZH-2715 by Logotyp (CC BY 4.0), source 15,028 tris / six draw batches near, 1,991/one far; independent native geometry 72/72 and caster 101/101, seat/cab proof uses source-matched test-only rig, not missing release GLB. Sourced quartz 149 groups: 5,416/5,416 geometry/pose/PBR checks, corridor 4,381/4,381, 1,529 original road rings retained. Cargo compaction removes unused vertices only; 60/60 native checks. Lazy shrub atlas use retains visible geometry, 2,884/2,884. Raw evidence is captured from Godot 4.6.3 on desktop renderer, not Blender or Samsung hardware.

## Evidence / regression commands

The actual screenshots (matched comparisons, except explicit in-game single shots and isolated vehicle fixture) are in [`evidence/dec25`](evidence/dec25/). Test scripts are tracked; from a hydrated checkout run:

```sh
godot --headless --path . --script qa/district_people/facade_dispatch_index.gd
godot --headless --path . --script qa/district_people/facade_lane_bins.gd
godot --headless --path . --script qa/source_door.gd
godot --headless --path . --script qa/source_door_pages.gd
godot --headless --path . --script qa/market_cargo_source_art.gd
godot --headless --path . --script qa/flowering_shrub_source.gd
godot --headless --path . --script qa/shoulder_stones_source.gd
godot --headless --path . --script qa/clinic_service_geometry.gd
```

## Existing APK / authorized package identity

Last delivered APK: `OROM-Code36-ARM64.apk`, versionName `0.5.8`, code 36, 173,063,282 bytes. SHA-256 `d34dd278ad21033380d9f696153fe58051bd28a19f1473fde5b94fc414108bd1`. Source branch `jarvis/panj-visual-integration-code33`, commit `1c0401a5e5f3269f742ceaf82bbd75e99d87a950`, tree `2304f727cfe2aea1ba9661aca5cf46cfaf4bcdf4`. Package `com.orom.stillwaters.optimizedworld`. Update signing certificate SHA-256 `340ad30aeded5f27e2b780a9c542f18499d603b7842bf02ea3244697639a1f2a`. The original artifact is now backed up publicly on [GitHub Releases](https://github.com/Khayom1/orom-game/releases/tag/orom-code36-android-backup): [download the exact Code36 APK](https://github.com/Khayom1/orom-game/releases/download/orom-code36-android-backup/OROM-Code36-ARM64.apk). GitHub displays the recorded SHA-256 exactly, and the release tag resolves to source commit 1c0401a5e5f3269f742ceaf82bbd75e99d87a950. This is the existing artifact, not a newly built APK. Ask the owner for access to the original artifact and existing authorized signing material if required; never store the private key, passwords, secrets, or personal access links in this public repository. Do not falsely mark review source as the APK or change the certificate.

## Remaining work and acceptance gate

High-detail Astra G, Corolla, W202 and other locally authored complex building shells still need genuinely suitable redistributable source replacements. Reject low-detail, ripped or incorrectly identified assets. This pass does not claim complete Forza Horizon 5 parity. Maintain native 100% screen resolution, fixed 17:00, player and traffic safety, at least 30 FPS on Samsung Galaxy A35 5G (target, not verified). Preserve content; optimization must avoid invisible/unchanged work, use realistic LOD, instancing, spatial indices. Validate real physical Android device by approved APK and test on all regions rather than extrapolate from desktop software frame rates. Keep original game, package and previous version intact. Publish each completed source checkpoint and update this handoff before losing execution time; use official GitHub release storage for APK binaries where access permits, not oversized normal Git blobs.

### Sequential follow-up: Corolla S

- `f2e244fe623d59c0db10628f16187e6adbfb9577` restored the original exact R4 near/far model packs for the existing North American 2012 E140 facelift S (old R3 failed optics); native test 65/75 → 79/79, original coordinate fit retained. This is restoration, not a borrowed whole vehicle.
- Source-licensed graphite textile replaces an existing seat insert; native 12/12, original 888 indices and material roughness, no added draw. [Before/after](evidence/dec25-corolla/) is a native isolated car fixture. [Corolla handoff](COROLLA_MODEL_HANDOFF.md) documents why an E180 and other incompatible/unclear-licensed candidates were rejected. Still requires high-detail full exterior and cabin source; do not call this a complete photorealistic replacement.
- Localized Corolla low/high optical emission: 85/85 native checks, near/far bowl and lens retained, no additional draw, matched lens crop clipped white pixels 4,894→414. See [native fixed-camera comparison](evidence/corolla-2012/README.md). The next sequential job is Opel Astra G. No APK or physical A35 benchmark yet.

### Sequential follow-up: Opel Astra Classic II, 2007 five-door

The correct whole source model was not available without credentials (SomeKevin's official asset endpoint HTTP 401; no viewer extraction); no wrong sedan/wagon/three-door substitution. Visible bald tyres resulted from omission of 280 tread blocks from the authored master. Restored all five rows × 56 original blocks as mipmapped shared normal/occlusion on the existing wheel surfaces, unchanged far geometry, wheel/cabin and physics. Native 36/36 wheel tests and 12,180 corner comparisons, no added draw or triangles. [Matched native screenshots and source](review/astra-wheel/README.md). This is wheel improvement, not exterior/cabin replacement. Next lane Mercedes W202. No APK or device FPS proof.

### Sequential follow-up: Mercedes W202 traffic

Replaced rudimentary front grille/headlamp artwork with public-domain photographic optics from the correct W202 Esprit; body geometry remains old, not a full replacement. Four official licensed complete-model downloads returned 401; no unauthorized viewer extraction. Fixed the driver's visible foot below the sill across all 84 adult roster profiles; native result 2,858/2,858, 496,859 skinned vertices per orientation, min lowest point −22.5→+282.9 mm, min roof clearance 16.3 mm, rollover attachment intact. Draws 14/9 unchanged, near/far triangles 13,650→13,552 / 3,198→3,158, 101/101 traffic solar-shadow checks. [Native matched evidence](review/w202-optics/README.md). The owner clarified that Corolla and Opel require full body quality improvements, not isolated material work; latest follow-up is a comprehensive Corolla body review against real multiview references and an original Opel model download requiring Sketchfab login. No new APK.

### Corolla whole-shell refinement after owner review

Owner rejected the earlier shape and asked for all-side photos and drawings. Official USA Toyota 2012 brochure and specification references in `COROLLA_S_BODY_SECTIONS.md` informed the body sections. Rejected first sculpt due to dent-like front bumper and hood artifacts; final continuous fair sculpt updates both near/far original geometry (15,170 / 4,102 vertices changed >10 mm), retains exact wheels/seat anchors, 84,998 / 16,904 triangles, 100/60 near/far surfaces, roof liner ray escapes 4/96→0/96. Verified 85/85 art and 12/12 textile. Near packed+far increase 46,554 bytes. [Five-angle proof summary](evidence/corolla-s-body/before-after.jpg); [four-view author drawing](evidence/corolla-s-body/four-view.png) is a drawing from the revised game model, not a Toyota factory blueprint. Lenses, grille and wheel detail still fall short of photorealism; no full external replacement found. Do not claim complete high-end fidelity, Android FPS or APK.
