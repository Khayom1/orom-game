# OROM execution ledger — 15 December2026

This file tracks implementation, evidence and remaining product work across the
0.4 continuation,0.5 product work and rural expansion. It is not a completion
claim. Tests do not establish visual quality or Galaxy A35 performance.

| System | Implemented and preserved | Evidence / next concrete gate | Remaining limits |
|---|---|---|---|
| Android baseline | Native ARM64 offline product, existing development signer pinned before/after export, source identity, strict permission/ABI/license checks | Recovery89b6485/code11/run49512732095 independently accepted: ARM64/v2-v3/source/notices, Android11+20+23 and actual44.7s mixed-audio movie. Newer source15 CI49526134628 failed herd teardown before APK export; source16 needs its own complete run | No physical Galaxy A35 or ARM64 installation target;0.2 has a different signer and cannot receive an ordinary in-place0.5 update; no production key |
| Controls / player | Hidden lower-left-quarter dynamic joystick, continuous speed, independent touch, first/third/focus cameras, actual local-depth buoyant swimming and physics-timed jump | Native swim35, rural water28, NPC27, actual main swim render11, jump15/render5; exact-source Android replay required | Several action transitions remain procedural; no fully retargeted seated/sleeping motion capture |
| Beach / weather | Original shoreline, wet/dry sand, footprints/ripples, lodging, atmospheric fronts,24active-minute day | Exact old shore anchors retained; climate and guest arrival gates | Ground deformation is a bounded visual approximation; no full fluid simulation |
| Rural world | Continuous1536×2048m district,2.79km named roads, Bogiston/Chashmasor plus original Sarband, orchards, stream, three bridges, hills, spring | Fresh13layout checks; continuous1547.679m input-driven trip crosses all three physical decks and passes10 checks | Fictional authored geography; rural architecture remains stylized, not photogrammetry |
| Elevated water | Shared finite surface provider, continuous incised bed, wading, explicitly requested hand contact, physical stone skips/sinking, pooled ripples, continuous lake mouth | Fresh28water,14stone,7actual-render checks;361geometry samples have under3mm maximum surface error | Shallow authored stream, not fluid simulation; rectangular water footprint is conservative at banks |
| Streaming / budget |64m cells, worker geometry, bounded physics/observers/pins, near/medium/coarse terrain, whole-world visual HLOD, incremental buildings,48prebaked meshes; bounded staged vegetation construction and internal coarse-edge coverage | Fresh16seam checks and6actual paired-render checks; retained output/collision/resource gates for staged vegetation | No A35 FPS, battery or thermal claim; main-thread budget is soft and reported; temporary coarse boundary faces remain less detailed than loaded ground |
| Owner performance controls | Independent persistent upper-left render FPS switch,30/60/120caps; explicit30–300s ordinary-game recordings with raw render intervals, menu separation, p50/95/99 and sampled memory | Native39 instrumentation,21cold-setting/input assertions and22actual Mobile UI/ordinary-benchmark checks passed locally; exact-source CI replay and Android touch gates remain required | Render callback timing is not compositor/GPU completion timing. No A35 minimum30 or actual120claim; battery/thermal unavailable. Scenario labels are owner-selected, not automatic proof of travel |
| Buildings | Original3cabins, Sarband3homes/tea,6newhomes and bakery/workshop/tea, real doors, interiors, lamps and furniture | Existing household tests plus12new content checks; physical roof/support | Sleep is supported bed-edge rest, not lying sleep; some furniture is scenery |
| People / families |6beachguests+6Sarbandadults+12newadults, stable homes/relations/jobs/needs/food, near physical/far bounded routes, persistent memory; physical local obstacle detours/waiting without discarding owned goals | Actual31obstacle checks plus retained crowd8/swim27/village35/rural41/beach16 and unchanged delivery14; final observer movie/platform gates required | No generated conversational AI; new personal facts use authored Tajik subtitles; planning time cap is soft |
| NPC ownership / trips | Existing owner permission plus distinct working pickup, finite cargo, actual owner approach/boarding/steering/exit | Loaded physical fixtures, actual grade/loop tests, delivery dispatcher gate | One actual scheduled local delivery route passes14checks across two staged scheduled cycles; no general road traffic, bus or tractor fleet claim |
| Vehicle | Sarband4×4, independently owned household SUVs, original Dehqon pickup with different body/cabin/bed,4doors/hood/tailgate/suspension/lights/audio | Real tyre/load/brake/mixer tests, cockpit inspection; bridge and long travel | Models are original approximations, not licensed exact Toyota assets; no live rendered mirrors |
| Phone UI | Physical blue handset, draw/pocket, pages/folders/dock/Finder/widgets/quick panel, responsive touch | Retained native phone/hand/Android input gates | Original OneUI-inspired simulation, not Samsung OS; no external Android installs |
| Camera / gallery | Real engine front/rear/selfie JPEGs and bounded AVI image sequence, gallery view/delete/restart | Native Android photo survived force-stop; native camera/video tests | In-phone AVI is silent12s/120frame capture; no native MP4 encode or portrait depth bokeh |
| Maps / companion | Real whole-world roads/stream/POIs/zoom/pan/route, live cars and consented friends; bread inventory and manual world save | Full-world map/counter integration and rendered phone check | Road graph route ends with an explicit walking segment; no turn-by-turn speech |
| Calls / messages | Actual LAN calls, permission on demand, bounded PCM microphone transport, history/messages/location consent | Accepted Android two-call microphone lifecycle and real process networking gates retained | No encrypted transport, Opus/AEC, media transfer or host migration; synthetic Android audio is transport proof |
| Music / creative apps |3original optional offline tracks, music transport, notes/calculator/clock/flashlight, internal app store | Existing phone persistence/app gates | No claim of professional recorded Tajik music performance or functional external VPN |
| Audio / speech | Existing spatial environment/foley,121Tajik clips, vehicle RPM/tyres/horn, real mixer evidence | Actual native audio movie/mixer tests; manifest/license hashes | One Meta MMS base voice with register/pitch variations; CC BY-NC4.0 prevents an unrestricted commercial speech release |
| Nature | Existing birds/shore life; rural tree/grass instancing; four original15-bone goats with real near capsules, needs, drinking contact, refuge and distant simulation | Fresh fauna18/full-world18, cold-save29 and228two-process LAN checks; actual main-herd render3 | Stylized animal anatomy/procedural gait; no animal audio, fur simulation, foot IK or broad ecosystem/reproduction claim |
| World persistence | Atomic length/SHA256-checked file plus backup, terrain prefetch, stable doors/cars/cargo/families, guest/offline isolation; private vehicle loans survive cancelled Join and temporary Host grants | Retained21two-process recovery checks plus fresh14session checks using actual ENet and atomic save files | Rural candidate still needs its own exact-source Android build; local proof is not Android acceptance |
| Safety / privacy | No paid API, no external account/ads/commerce, no arbitrary RPC node/object creation, bounded payloads/coordinate validation, host authority | Existing adversarial LAN and APK permission gates; rural privacy tests | Physical device and real two-phone network conditions remain untested |

## Work currently being closed

The source16 continuation preserves all earlier systems. It additionally fixes
paused music restarting, the pointed player thumb target, invisible pocketed
handset pose work, and Escape immediately reclosing Settings. The orchard uses
conservative per-tree color LOD with original meshes/colliders; the water avoids
zero-weight distant-sky shading. Same-scene render acceptance still requires
the exact-source A/B gate, including observed lighting convergence. A failed
first comparison is retained rather than relabeled successful.

The normal24-minute observer is now a separate source-bound CI job with durable
minute/process records and ordinary audio/autosave. A70-second local prefix is
only harness validation. The previous20-minute partial observation and the
lost local source15 profile packet cannot stand in for complete new evidence.

- Preserve verified NPC delivery/cold recovery, private per-profile conversation
  memory and the corrected typed driver reservation in the final full-source gate.
- Complete final two-process rural LAN and rendered quality inspection; actual
  bridge/continuous1.55km travel already passed10native checks.
- Preserve the verified small farm herd in final source-bound Android tests;
  it is a bounded pasture simulation, not a complete ecosystem.
- Rebuild provenance, re-run preserved tests, publish source checkpoint, execute
  real Android Actions, independently download and inspect exact-source outputs.
- Collect final native screenshots/movie/profiling with source identity and
  retain precise remaining work in the final handoff.

## Live requests

The owner-managed inbox is read from the latest branch version at
`https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md`.
Do not merge or overwrite that branch. LR-001 was read on15December2026 and
acknowledged with the exact location in the main chat; its connection-test
acceptance requires no game code. Re-read after significant checkpoints and
before finishing; newly read IDs must be acknowledged and verified individually.

**LR-002: corrected locally, broad audit/platform acceptance still active.**
Actual weighted-skin phone/stone contacts, low-speed physical tyre support and
physics-timed jump have native and inspected rendered evidence. The same audit
also corrected the guest climate double advance and non-focus phone pocketing
that cancelled a held movement input. See QUALITY_LIVE_REQUESTS.md for exact
source boundaries and initial failures; no cosmetic/perfect-art claim is made.

**LR-003: implemented, locally rendered/verified.** Actual sole contacts, lit
nonemissive marks, suitable surfaces and day/night/fade pass20native/14render
checks; exact-source Android gates remain required.

**LR-004: implemented, locally played/rendered.** Shared actual water motion,
coherent skin/capsule/head, wade/swim/shore transitions, held object ownership,
NPC and real LAN swim heading are integrated.35player/28rural-water/27NPC/
61realLAN and11full-main render checks passed locally. New platform acceptance
must belong to this source. See SWIMMING_LR004.md.

**LR-005: active, auditory acceptance explicitly pending.** Actual mixed audio
was supplied to the supported video review tool, which reported audio input is
not available to this model. RMS/asset/event checks cannot establish pleasant
sound. Bounded visual/audio root-cause work and matched final software profiling
continue. No physical A35 frame rate, acoustics, battery or thermal claim.

**LR-006: implemented and native-verified; final combined-source acceptance
pending.** Actual31checks establish original-goal arrival around the unchanged
main SUV, support/body-aware detours, blocked passage waiting/removal and
household reservation continuity. Original crowd, swimming, resident and
two-cycle delivery gates pass. The actual observer movie, final Android source
and performance evidence remain independent gates. See NPC_OBSTACLES_LR006.md.

**Upgrade safety:** ANDROID_UPGRADE_05.md records the independently downloaded
official0.2/accepted0.5 certificate mismatch. Missing signing cache now stops
the build rather than silently breaking future updates. No physical-device
backup/restore or safe uninstall is inferred from certificate inspection.

**LR-007/LR-008/LR-011:** one-time factual health/recovery acknowledgments are in
PR2 with dated source/run state. They are not a continuing liveness promise.
**LR-009/LR-010:** accepted in full; ambitious world/human/graphics/audio work
and physical-device performance acceptance remain open. Owner FPS/benchmark
instrumentation does not establish artistic parity or physical A35 performance.
**LR-012:** accepted on15December2026 from inbox blob
`4ebaa1feceb6e2f4a48b5fd5e69af9680d6d0e5c`. Coherent source is preserved in Git,
important generated evidence in durable owner storage, and recoverable executor
failures are diagnosed without bypassing access/security/session boundaries.
The engineering checkout recovery does not assert control over the owner's
ChatGPT Android connection. The separate inbox remains owner-managed.

**LR-013:** read and acknowledged at2026-12-15T12:47:58Z; PR2 records actual
44/44 completed render work, last durable529e922 source, executing FPS/display
validation and pending herd/full-day/Android gates. No genuine blocker or owner
action was needed at that checkpoint. Recoverable QA failures and true access/
execution blockers remain distinct; notify through PR2 if a real blocker arises.
