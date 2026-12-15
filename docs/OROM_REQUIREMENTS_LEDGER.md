# OROM execution ledger — 15 December2026

This file tracks implementation, evidence and remaining product work across the
0.4 continuation,0.5 product work and rural expansion. It is not a completion
claim. Tests do not establish visual quality or Galaxy A35 performance.

| System | Implemented and preserved | Evidence / next concrete gate | Remaining limits |
|---|---|---|---|
| Android baseline | Native ARM64 offline product, persistent development signing cache, source identity, strict permission/ABI/license checks | 8b9c6b2 accepted run49483302613; four artifactZIPs/ARM64/source/signature/Android11+20+23/native32.95s movie independently verified | No physical Galaxy A35 or ARM64 installation target available; no production key |
| Controls / player | Hidden lower-left-quarter dynamic joystick, continuous speed, separate camera touch, context, first/third person, phone focus, foot IK/gaze, swim/jump | Retained movement, touch, animation, Android replay gates | Several action transitions remain procedural; no fully retargeted seated/sleeping motion capture |
| Beach / weather | Original shoreline, wet/dry sand, footprints/ripples, lodging, atmospheric fronts,24active-minute day | Exact old shore anchors retained; climate and guest arrival gates | Ground deformation is a bounded visual approximation; no full fluid simulation |
| Rural world | Continuous1536×2048m district,2.79km named roads, Bogiston/Chashmasor plus original Sarband, orchards, stream, three bridges, hills, spring | Fresh13layout checks; continuous1547.679m input-driven trip crosses all three physical decks and passes10 checks | Fictional authored geography; rural architecture remains stylized, not photogrammetry |
| Elevated water | Shared finite surface provider, continuous incised bed, wading, explicitly requested hand contact, physical stone skips/sinking, pooled ripples, continuous lake mouth | Fresh28water,14stone,7actual-render checks;361geometry samples have under3mm maximum surface error | Shallow authored stream, not fluid simulation; rectangular water footprint is conservative at banks |
| Streaming / budget |64m cells, worker geometry, bounded physics/observers/pins, near/medium/coarse terrain, whole-world visual HLOD, incremental buildings,48prebaked meshes; bounded staged vegetation construction and internal coarse-edge coverage | Fresh16seam checks and6actual paired-render checks; retained output/collision/resource gates for staged vegetation | No A35 FPS, battery or thermal claim; main-thread budget is soft and reported; temporary coarse boundary faces remain less detailed than loaded ground |
| Buildings | Original3cabins, Sarband3homes/tea,6newhomes and bakery/workshop/tea, real doors, interiors, lamps and furniture | Existing household tests plus12new content checks; physical roof/support | Sleep is supported bed-edge rest, not lying sleep; some furniture is scenery |
| People / families |6beachguests+6Sarbandadults+12newadults, stable homes/relations/jobs/needs/food, near physical/far bounded routes, persistent memory | Real path and needs tests; cold-save and new two-process rural tests | No generated conversational AI; new personal facts use authored Tajik subtitles |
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

**LR-002: in progress.** The latest owner inbox was read and acknowledged in chat.
The requested phone grip, parked-car drift, stone handling and jump-animation
defects require reproduced causes, implementation and actual rendered gameplay.
The related client-clock defect has been reproduced and corrected with10focused
checks and the unchanged real LAN timing assertion. Vehicle drift was separately
reproduced on10-degree slopes and at the actual beach parking spot; its repair
and the hand/jump reviews are not complete at this checkpoint. Existing work is
preserved, and unrelated new expansion is not taking priority over these fixes.
