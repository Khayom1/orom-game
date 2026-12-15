# FAUNA-01 — frozen implementation and integration handoff

State: **BLOCKED — shared LAN and combined release acceptance remain open**.
UTC: 2026-12-15 16:27:54 UTC. Owner: OROM Fauna. Draft PR: [#4](https://github.com/Khayom1/orom-game/pull/4).
This record freezes the completed scoped implementation and its actual evidence;
it does not declare all OROM, physical-device performance or commercial quality complete.
No Fauna engine is active at this dated handoff. LR027 follow-on allocation is
being coordinated; the old FAUNA-02 hens idea is not automatically activated.

## Exact sources and recovery

- Required baseline: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
- Frozen product/asset source: `94b5f9798a7fe426354247a9efb699dcb2ca08f1`, tree `e8eeeac16ab8f47b5a1e6ec66af77bce4953f413`.
- Frozen QA/capture-harness source: `9128dede07eb8beb06a2b84cb4275b5b8950de0b`, tree `323f74a6e8d57cfc43971649af2852d13ff56fbe`.
- The subsequent handoff publication changes only owned documentation/status. Its exact branch tip is recorded in PR4 and the PR2 end notice; the immutable source above is the tested code.
- Official Godot `4.6.3.stable.official.7d41c59c4`, executable SHA256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
- Native renders: Mobile/Vulkan1.4.305, llvmpipe LLVM19.1.7,1280×720,0.85 scale. No physical A35 measurements.

The original workspace became read-only. It was retained. Recovery used a normal
independent exact Git clone/detached baseline in writable temporary storage,
verified own assets/engine/driver and fresh native imports. No remount, access
bypass, other task's files or shared caches were changed. Local equivalent
commits are retained as named branches; remote publication used full-tree equality
and a lease against the exact previous own-branch head, without reset/force push.

## Product changes

The original authored goat was refined in place: tapered leg proportions,
withers/face changes, attached facial features, quieter coat and flat split
cloven hooves replace the earlier rounded cylinders. Original15 bones, hierarchy,
rest/inverse-bind matrices, two surfaces and original muzzle/sole anchors remain.
The GLB has9,640 triangles/5,170 vertices/395,492 bytes, compared with
11,834/6,477/492,308. This is18.54% fewer triangles and19.67% fewer file bytes;
it is not a demonstrated device-FPS improvement. New GLB SHA256:
`eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3`.

Actual capsule displacement drives a staggered four-beat gait. Native support
queries maintain planted world targets; lightweight slope alignment and bounded
two-bone solves preserve contact. The corrected turn uses per-foot predicted
reach, short corrective steps and final solved-bearing validation before a hoof
callback. It avoids whole-body pose resets. Far/near support reacquisition and
fast fleeing have separate actual native regressions. Mask1 support, native
capsules and original collision/authority/save identity rules remain.

Goals persist until actual arrival and dwell starts there. Actual rain/night
shelter, water/needs and finite flee targets remain. Local navigation handles
real parked vehicles with169 cells,12cells/slice,40 shared query reservations,
one active job and48waypoints. Its2200µs allowance is a soft pre-query bound;
a native query can exceed it. An active search now rechecks the ordinary direct
horizon and releases an obsolete detour promptly after an obstruction clears.
No save/LAN field or four-animal identity is added.

Nine original synthetic CC0 cues provide variation for bleats and soft/hard
hoof landings. They total172,716 WAV bytes, mono24kHz16-bit, maximum1.06s.
The lazy4voice pool/9stream cache,2call cap,24m call/9m hoof ranges, bounded
cooldowns and occlusion work prevent continuous noise. Nature/Effects controls,
quiet rest/night/weather and actual contact callbacks are respected. Independent
application pause/focus blockers require both to clear before the same playback
continues. Actual mixer retirement is observed; these are authored synthesis,
not field recordings or subjective naturalness acceptance.

## Actual verification and raw failures

| Gate | Actual result | Evidence/source scope |
| --- | --- | --- |
| Original fauna and assembled fauna |18/18;18/18|final_native06,100 runtime/asset hashes unchanged|
| Original cold restart/save |18write +11read|two native processes, original assertions|
| Original session save |14/14|final_native06|
| Motion / turn / flee / lifecycle |12/12;10/10;8/8;17/17|retained unchanged gait/assets; native05 differs only in later navigation|
| Cleared temporary obstruction |RED9/10 → GREEN10/10|current navigation, actual removable physical obstacle|
| Original parked-SUV behavior |20/20|unchanged gate on corrected navigation|
| Native audio / focus / pause / retirement |29/29|14 unchanged executable/asset files;23 originalWAVs retained|
| Original Python suite |224passed|historical final_native06 suite|
| New strict capture completion tests |14passed|separate new suite; not a fresh combined238 run|
| Asset validators |6passed|five existing validators plus original audio assets|
| Bounded writer |3parses0;native03 9/9|364,888 values;375 real samples and complete prior progress round-trip|
| Six-fixture profile |baseline05 65/65;candidate04 66/66|same profile QA,31 source hashes bind; raw intervals preserved|
| Full-main candidate05 |100/100,exit0|all98 originals +2 additions; complete375samples/27PNGs/movie|
| Historical full LAN |candidate228checks/4fails;baseline235/5|bothFAILED; shared lead correction/native acceptance pending|

Writer native01 failed the capture parse; native02 passed all parses but failed
one small-vector semantic check. Native03 preserves legacy vector/nonfinite
behavior and passes9/9 with retained intentional NaN/exponent warnings. It
writes10,297,521bytes using1,258stores and an8,192-character buffer; +2,268bytes
is only net static-counter change. Maximum childRSS264,100KiB is a different
measurement. The full-main completion below is a separate actual run.


Source receipts bind all100 native06 runtime/asset files and31 profile files to
the frozen source. Native05 predates only the navigation correction; its original
metadata is retained and is not relabeled as a fresh final-source run. Exact
unchanged gait/audio files support their retained scoped results. The final
recovery/behavior and original gates cover the changed navigation separately.

The turn regression was RED overall: 6/10 passed and 4 failed. With unchanged
criteria the corrected run passes 10/10: max target error0.250891→0.071640m, plantedXZ0.115128→0.000252m,
minimum authored-bearing clearance-35.815→-8.787mm within the retained-18mm
tolerance, valid landings24/26→27/27. This is not zero penetration. Actual
costs include28 corrective steps,3 replans,22 provisional contacts rejected,
peak7 rays/8solves per pose and zero global resets.

The full-main03 recording correctly remains FAILED: 96/98 passed and 2 failed because goat04 waited outside
storm cover too long; the original80-frame interval remains. A real removable
obstacle reproduced stale search: RED9/10,18decision ticks/3.950 simulated
seconds/350queries before resumption; GREEN10/10,1tick/0.2667seconds/3queries,
one cleared route and no unnecessary detour. The unchanged20-check parked-SUV
behavior gate still passes with a1.476m detour and16.06mm maximum physics step.

Main04 printed98PASS and saved27 images, but native termination left an empty
final report and unfinalized AVI. It remains FAILED/INCOMPLETE. Max-child RSS
2,229,724KiB and possible leadNight02 overlap are recorded; OOM/root cause is
not established. The QA writer now traverses retained data through a bounded
buffer and flushes/renames a same-directory .part. Original six world-cleanup
process frames occur after gameplay/audio checks and before serialization.
All98 gameplay checks/80refuge frames are retained with two additive cleanup/
checkpoint checks. The strict launcher requires full report, matching progress,
correct marker, finalized movie/audio/footer/count and clean exit.

### Completed candidate05 — source9128

Actual16:17:01.175155–16:19:48.095844UTC,166.912s,exit0,unchanged360souter,
no timeout. Explicit Terrain terminal release and lead no-engine confirmation
preceded the granted16:17–16:24 interval. No host-wide exclusivity is inferred.
The preserved native warning reports685.0MiB disk space; no native/script/leak
errors occurred. Source and official engine stayed unchanged.

All100 checks pass. The first98 names/order and33 static original check calls
are unchanged; two additions require actual world retirement and successful
checkpoints. All52 incremental checkpoints succeed. The report preserves375
consecutive observations (frames20–394), all4IDs in every sample,27 original
images,11 stages and14 bounded waits. The original80-frame refuge function is
unchanged; four actual arrivals and dependent night recovery now pass.

Final JSON8,836,653bytes, SHA256
`12335066906782da0806afa7dadd35dd6dd67da71fbd3b4bf248410d9f693dfa`.
Completed progress matches that hash. Thirty report and5launcher source hashes
match both Git blobs and local files (32unique files). Properly finalized AVI
has402frames/26.8s and1,286,400stereo48kHz PCM frames, with matching footer;
SHA256 `7a51d66a1791c6160e6a39d9974cfe17fdb6e03683ee2fe175ecb58f3e389e10`.
Frame accounting is19setup +375gameplay +2audio-retirement +6cleanup =402.
Movie encoding15fps is not real-time or physical-device performance.

Actual main WeakRef retires over the original6cleanup frames, render395→401.
Static memory changes194,023,323→95,079,902bytes, a net observation. Writer
8,192character buffer/1,080stores/4.0549s completes atomically. Max childRSS
2,144,188KiB is not aggregate host/GPU memory or a demonstrated causal reduction
from the interrupted04 attempt. No OOM root cause is inferred.

The native soundtrack has2bleats,91hoofs and291advancing playback observations.
All91 hoof events match a same-goat supported stance marker in the same frame,
maximumXZ0.0002516544m. This does not replace exact callback-time/skinned-sole
proof. Master1,257,984frames,peak0.135822758,RMS0.012697223,zero discarded;
actual movie PCM1,286,400frames,RMS0.012556180,peak0.135803223,all finite.
Six playbacks/3Fauna actually retire; manager retirement is observed at504ms.

Whole-main contact audit includes5148supported/3903planted feet, maximum
plantedXZ3.483mm and target47.448mm. All27picture hashes match;25 are unchanged
from04 and both changed frames are directly reviewed. Picture-only bearing
samples cover416 finite hoof sets/416hits/6656authored vertices. Weak visible
weight, narrow-edge bearing, simplified anatomy and obscured bank-mouth views
remain explicit; no continuous natural-gait or subjective-listening approval.


Retained earlier failures include initial leg reach, detached facial features,
visibility/flee reacquisition, independent pause/focus ordering, queued audio
transition PCM, wrong-backend/incomplete captures, rejected seed-fixture
profiles, source16 baseline readiness failures and the workspace write fault.
Each correction has a new result; no old failure is renamed PASS.

## Scoped performance and visual limits

The baseline05 profile passes 65/65 and candidate04 passes 66/66 checks, using
the same six authored fixtures: near rest/walk, mid walk, far logic, production-recipe fog walk and
remote-near/local-far observer union. Each records60 raw rendered wall intervals,
with18-draw plus wall warmup. No MovieMaker/fixed timing is used. The focused
terrain has1056 triangles and excludes full-village streaming/NPC/LAN transport.

| Scenario | Baseline p50/p95/p99 ms | Candidate04 p50/p95/p99 ms | Candidate gait ms/interval |
| --- | --- | --- | --- |
| Near rest |118.864/192.880/252.591|51.158/73.753/91.410|0.481|
| Near walk |153.435/243.953/435.042|60.774/116.607/281.900|0.892|
| Mid walk |108.581/197.164/280.666|36.129/58.189/110.119|0.312|
| Far logic |62.743/128.442/178.178|29.173/55.477/179.995|0|
| Near walk, fog |114.423/267.122/446.351|63.792/107.258/261.255|1.043|
| Remote near/local far |31.841/84.679/219.645|19.366/36.646/44.694|0.599|

These differences are not attributable speedup. The zero-body far image is
byte-identical while timing differs greatly. Far p99 is slightly adverse;
lagged/repeated sampled-physics far median0.702→5.602ms and fogp95
61.224→64.759ms also remain. Variable elapsed simulation and arrivals, sequence,
shared load and retained richer QA dictionaries confound timing/memory.

Near-rest still performs240poses/1920solves over60 intervals; mid performs80
poses, farzero. Near remote observer retains full authoritative gait while the
local far ear emits no new cue. Profile navigation peaks8/40queries, but a
3558µs slice exceeds the soft2200µs allowance. These normal-route windows have
no active search/cleared-route event, so the separate recovery gate is its
proof. Audio peak2/pool4 and about0.1845MiB lower near buffer memory are measured;
textures are unchanged. The report contains all raw intervals and cost counters.

Original PNG review still finds rounded stylized heads/bodies, flat ears,
bead-like eyes, faceted horns, heavy dark hooves and limited pale-coat
variation. Some motion frames communicate weak weight. In flat18, sampled
bearing edges lie about-1.2 to+2.8mm from the support plane while other points
of those soles rise16–61mm. This is narrow edge contact, not broad flat bearing
or proof that cast shadows alone explain the visual gap. The diagnostic uses
16 authored ring points through the imported rig and one local support plane;
it is not a renderer skin readback or terrain sample below every vertex.
No AAA, photorealism or complete visual acceptance is claimed.

## Shared dependencies and concrete integration order

1. Lead reviews the frozen owned diff and source-bound originals. Preserve source16 APK/signature and other candidates; do not merge coordination/live branches.
2. Apply the small existing [proposal003](https://github.com/Khayom1/orom-game/blob/parallel/orom-fauna-quality/coordination/proposals/FAUNA-01.md#fauna-lead-003--package-original-fauna-audio-notices) for `export_presets.cfg` audio manifest/LICENSE includes and accurate `THIRD_PARTY_NOTICES.md` original-additions text. Both shared files remain untouched here.
3. In lead-owned `qa/product_capture.gd` and equivalent inspection fixtures, explicitly enable the new Fauna audio alongside the ambience that those fixtures already re-enable. Use `rural_fauna.shutdown_audio()` plus `audio_retired()` in the actual mixer-retirement barrier before freeing the main scene. Ordinary runtime already inherits the soundscape flag through the existing manager setup; it needs no new activation interface. Do not substitute a fixed frame wait for actual playback retirement.
4. Resolve the lead-owned LAN service diagnostic without weakening cooldown, food/stock, inventory, authority or phase checks. Candidate had228 checks/4failures; exact baseline235/5, including the extra phase wait. Fauna payload/authority/interpolation/restore subchecks pass, but the complete LAN gate remainsFAILED. Lead message012 and [PR2 comment7740913575](https://github.com/Khayom1/orom-game/pull/2#issuecomment-7740913575) report12 actual service traces confirming the client-clock/host-service courtesy mismatch: host19.896912s remains below the unchanged20s policy. The lead has a host-ACK last_service+21 QA correction under the original24/205/220 limits, but uninstrumented original acceptance is still pending. This is a lead-reported diagnosis, not a Fauna rerun or shared-file grant.
5. After the shared correction is reviewed, run genuine original two-process service/meal/authority checks on baseline/candidate and run all original combined native/render/Android/signature/ABI/soak gates on the reviewed integration commit without a skip marker. No duplicate helper CI/export was launched.
6. Review actual continuous hoof weight/anatomy and listen to the native soundtrack; perform sustained physical A35 Balanced fog/village/near/far playability, heat and interaction acceptance. This candidate is not in the owner's current source16/code16 APK.

No shared ownership transfer is inferred. The prior hens candidate remains
unassigned at this read. LR027 proposals below await exact lead-managed IDs,
source and sequencing; no extra external session or hidden continuation exists.

## Reproduction commands

Use the pinned engine/hash, normal own asset imports and a new label/prefix so
existing evidence is never overwritten. These are commands for the next reviewed
integration verification, not additional work launched at this handoff.

```sh
python3 tools/fauna_quality_verify.py --godot /absolute/godot-4.6.3 \
  --only fauna,world,motion,turn,flee,recovery,behavior,lifecycle,cold-save,session-save \
  --label reviewed_integration_01
python3 tools/fauna_quality_verify.py --godot /absolute/godot-4.6.3 \
  --only audio,python,phone-assets,settlement-assets,rural-assets,rural_vehicle-assets,rural_fauna-assets,audio-assets \
  --label reviewed_assets_audio_01
OROM_GODOT=/absolute/godot-4.6.3 VK_ICD_FILENAMES=/absolute/lvp.json \
  python3 tools/fauna_quality_render.py capture --run reviewed_integration_01
OROM_GODOT=/absolute/godot-4.6.3 VK_ICD_FILENAMES=/absolute/lvp.json \
  python3 tools/fauna_quality_render.py profile --run reviewed_integration_01
```

Run the audio gate without accelerated fixed simulation timing. The writer native03 reproduction argv, explicit retained input paths, source hashes
and all three parse commands are in
`evidence/fauna-json-native03-runner/receipt.json` in the final archive. Its marker
alone is not an acceptance condition: preserve exit/report checks. The original
`tools/test_rural_lan.py --godot /absolute/godot-4.6.3` remains the lead's
post-diagnostic combined requirement; no helper retry is queued.

## Original assets, durable evidence and hashes

All new model/audio assets are original procedural CC0; manifests retain
source/derivative hashes, authorship and generation method. No paid API,
unlicensed asset, external recording or imitation of a real person's voice
was added. Existing unrelated third-party voice licensing is unchanged.

| Saved deliverable | Library identity | Bytes / SHA256 |
| --- | --- | --- |
| [OROM-FAUNA-01-final-evidence.zip](https://chatgpt.com/library?file_id=libfile_46fb665d2fcc8191b185fc2a06ba2ad8&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |`libfile_46fb665d2fcc8191b185fc2a06ba2ad8`|92,754,555bytes;265entries; `e237b6741ba57fab4eb0c719cab5f714c3fb6de764525f9084e9ce8333129be9`|
| [OROM-FAUNA-01-final-gameplay.mp4](https://chatgpt.com/library?file_id=libfile_b31bfee053ac81918db36cca8014b1fd&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |`libfile_b31bfee053ac81918db36cca8014b1fd`|11,954,923bytes; `c6f909a8dd4abe7bb0adc39621f61ab2f444f4b7c3a22c173c8f1f6baa07e60f`|
| [OROM-FAUNA-01-source9128-native-evidence.zip](https://chatgpt.com/library?file_id=libfile_0bbb1d5647a081919a69248c3d7f0a6a&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |`libfile_0bbb1d5647a081919a69248c3d7f0a6a`|178,013,167bytes;280entries; `26302f81f0d9f14450e263696d35bc0c4f7a8f994e9940bda6790de0a96ccaf7`|
| [OROM-FAUNA-01-model-before.png](https://chatgpt.com/library?file_id=libfile_31c3c62871fc81918f8f2aa4a57442c5&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |`libfile_31c3c62871fc81918f8f2aa4a57442c5`|259,273bytes; `d60a08e258b553000553fcb3c7d9bc7735be93d7f5f482ed97dcedab80807822`|
| [OROM-FAUNA-01-model-after.png](https://chatgpt.com/library?file_id=libfile_2f933dad8a7c8191b5b2d7640489f75c&account_id=bedc8365-da9d-43be-8bce-3927852174b6) |`libfile_2f933dad8a7c8191b5b2d7640489f75c`|254,278bytes; `ac338d6baf24e0a6421f25530ecd41ba757fb39d06ba3ba84bec83aa2e56a058`|

The prior9128 packet retains complete FAILED03 and INCOMPLETE04 original media,
including the empty finalJSON and brokenAVI. Earlier native/audio/LAN archives
are indexed with their exact Library IDs/hashes in the final packet's
`evidence/PRIOR_LIBRARY_DELIVERIES.json`. Both ZIPs passed every-memberSHA256
and CRC verification. The final MP4 passed a complete decode without errors.


The evidence archive includes raw failures, completed native originals,
per-file SHA256 manifest, exact launch/engine/source receipts, actual profile
samples, resource reservations and reviews. Original AVI/PNG bytes are preserved;
the separate MP4 is a direct H.264/AAC viewing derivative with no scene edits.
The encoding's15fps is never a physical-device performance result.

## Owned file inventory

- `assets/audio/fauna/LICENSE.txt`
- `assets/audio/fauna/bleat_0.wav`
- `assets/audio/fauna/bleat_1.wav`
- `assets/audio/fauna/bleat_2.wav`
- `assets/audio/fauna/hoof_ground_0.wav`
- `assets/audio/fauna/hoof_ground_1.wav`
- `assets/audio/fauna/hoof_ground_2.wav`
- `assets/audio/fauna/hoof_hard_0.wav`
- `assets/audio/fauna/hoof_hard_1.wav`
- `assets/audio/fauna/hoof_hard_2.wav`
- `assets/audio/fauna/manifest.json`
- `assets/rural_fauna/goat.glb`
- `assets/rural_fauna/manifest.json`
- `assets/rural_fauna/provenance.json`
- `coordination/handoffs/FAUNA-01.md`
- `coordination/proposals/FAUNA-01.md`
- `coordination/status/FAUNA-01.md`
- `docs/FAUNA_QUALITY_AUDIO.md`
- `docs/FAUNA_QUALITY_ENGINEERING.md`
- `game/fauna_quality_audio.gd`
- `game/fauna_quality_gait.gd`
- `game/fauna_quality_navigation.gd`
- `game/rural_fauna.gd`
- `game/rural_goat.gd`
- `qa/fauna_quality_audio_test.gd`
- `qa/fauna_quality_behavior_test.gd`
- `qa/fauna_quality_capture.gd`
- `qa/fauna_quality_flee_test.gd`
- `qa/fauna_quality_json.gd`
- `qa/fauna_quality_json_test.gd`
- `qa/fauna_quality_lifecycle_test.gd`
- `qa/fauna_quality_motion_test.gd`
- `qa/fauna_quality_profile.gd`
- `qa/fauna_quality_recovery_test.gd`
- `qa/fauna_quality_turn_test.gd`
- `shaders/goat_coat.gdshader`
- `tests/test_fauna_quality_launcher.py`
- `tools/build_rural_goat.py`
- `tools/fauna_quality_audio.py`
- `tools/fauna_quality_render.py`
- `tools/fauna_quality_verify.py`

The cumulative ownership/skip-CI audit is in the evidence. At16:24:33UTC the explicit GitHub filters returned0 helper runs,0 repo
in-progress runs and0 queued runs. Source16 push49544759209 is completed/success
for baseline1ce only, not this candidate. A separate lead-local frozenNight
observer is reported active/granted after Fauna's actualrelease (PR2comment
7741768255); it is not our job or GitHub CI. No independent Fauna engine remains.
Fresh LIVE63c1a840996a127f8e818098a2686f94e9b52b45 includesLR027; ACK is in
PR2comment7741822152 and PR4comment7741822668. Registrye823ea6e, README0a1f3a9d
and assignedmessage6773f21a are unchanged at that read. LR026 requires no
immediate owner action. LR027 supersedes the one-follow-on limit; three concrete
quality packages are proposed for lead assignment, with one primary at a time.
No unassigned hens scope is activated. This is a FAUNA01 checkpoint/handoff;
the current session continues the authorized portfolio when exact sequencing
is assigned. A dated end notice remains required before the session ends. All helper commits use `[skip ci]`;
full integrated Android remains pending under the lead. This checkpoint/handoff is published in own PR4 and lead PR2. A later dated
end notice will distinguish the current and queued assignments before any
actual planned session end.
