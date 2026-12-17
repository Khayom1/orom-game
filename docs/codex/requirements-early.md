## Original requirements before LR-001

The 68 IDs follow [the preserved 16 December ledger, sections 4–8](https://github.com/Khayom1/orom-game/blob/3653645621643c757f4fdc8527ea8c2422080e4c/docs/OROM_REQUIREMENTS_LEDGER.md). Each row identifies the corresponding source requirement by ID. The ledger reconstructs prior requests from available records. It does not recover lost chat transcripts.

**16** means the function exists in [the signed 0.5.0 code16 source](https://github.com/Khayom1/orom-game/tree/1cefb799ad4b6519b02ead0aded31d546c5cdf31). The [acceptance receipt](https://github.com/Khayom1/orom-game/blob/28a6a6fb40199e76787629eac1b7d1c459e91d0f/docs/SOURCE16_ACCEPTED.md) covers that delivery only. File names without directories refer to scripts under `game/`. Later commits identify review candidates with separate tests. All post-baseline visual assets still require owner review. Historical measurements below come from those records. They have no standing as new measurements.

| ID | Requirement | Implementation and evidence | Gap or next check |
|---|---|---|---|
| H01 | Peaceful offline Android | 16, `project.godot`, `export_presets.cfg` | Check fresh offline launch and permissions on ARM64. |
| H02 | Hidden floating joystick, analog walk/run and independent camera | 16, `touch_controls.gd`, Android input replay | Repeat three touches, resume, cancellation, driving and swim without a Run button. |
| H03 | Invisible centre-ray interaction | 16, `interaction.gd`, `qa/control_context_test.gd` | Check range, walls, occupied hands, gestures and stale targets with LAN. |
| H04 | Natural first/third-person body | Partial, `character_visual.gd`, `limb_ik.gd`, `docs/PLAYER_STARTUP_05.md` | Inspect anatomy, gaze, weight transfer and sliding across slopes and transitions. |
| H05 | Anticipation, takeoff, recovery | 16, `jump_pose.gd`, `qa/jump_capture.gd` | Recheck standing/running contacts and ceiling interruption. |
| H06 | Automatic swimming | 16, `swim_motion.gd`, `swim_pose.gd`, `docs/SWIMMING_LR004.md` | Repeat NPC, bridge, camera, waves, dry return and HUD regressions. |
| H07 | Finite stones, grip, skip, sink | 16, `stone.gd`, `shared_objects.gd`, `docs/HELD_POSES_LR002.md` | Reinspect hand, release, placement and multiplayer exclusivity. |
| H08 | Peaceful responses | Partial, `npc.gd`, `bird.gd`, 6135787 horn response | Verify warning, flight, regrouping and goal recovery. |
| H09 | Sit, reach, gaze, breathe, hum, speak | Partial, `resident_activity.gd`, `character_visual.gd` | Author supported lying/rest, fine expression and interruption transitions. |
| H10 | Wetness, cloth, hair, grass and wind | Partial, `ripple.gd`, `shaders/foliage.gdshader` | Inspect local contacts and add bounded cloth, grass and hair response. |
| V01 | Detailed original SUV | 16, `tools/build_vehicle.py`, `docs/VEHICLE_05.md` | Preserve older unbranded 200-class reference. Verify LR-127 Prado 120 separately. |
| V02 | Four doors, hood and boot | 16, `vehicle_door.gd`, `qa/vehicle_test.gd` | Check obstruction, release after hold, seat and LAN ownership. |
| V03 | Driver/passenger controls and cameras | 16, `vehicle.gd`, `qa/vehicle_capture.gd` | Recheck cabin lag, restricted controls, safe exits and replicas. |
| V04 | Contact forces and mass | 16, `vehicle.gd`, `docs/VEHICLE_PARKING_LR002.md` | Test steering, gradients, traction, loaded travel and LR-129 residuals. |
| V05 | Wheels, lights, wipers, horn and audio | Partial, `vehicle.gd`, `tools/vehicle_audio.py` | Live mirrors remain open. Compare RPM, wet-road and night feedback. |
| V06 | Natural boarding, steering and exit | Partial, `character_visual.gd`, 7957a25 steering | Recheck body support, full-turn fingers and replicated poses in motion. |
| V07 | Vehicle ownership and consent | 16, `village_vehicle.gd`, `qa/world_save_session_test.gd` | Preserve loan identity through Join cancellation, Host, restore and disconnect. |
| V08 | Real utility vehicle and NPC driver | 16, `rural_pickup.gd`, `rural_delivery.gd`, `docs/RURAL_DRIVER.md` | Verify two deliveries with finite cargo and driver reservation. Expand traffic cautiously. |
| P01 | Blue A35-inspired model | 16, `phone_model.gd`, `docs/PHONE_05.md` | Inspect grip, dimensions and material at close range. |
| P02 | One UI-inspired home, dock, folders, finder, widgets, quick panel | 16, `phone_ui.gd`, `qa/phone_capture.gd` | Reconcile J4 routes and responsive input with original artwork. |
| P03 | Draw, pocket, screen and camera focus | 16, `phone.gd`, 8ce455b lifecycle | Check event order, background work and movement ownership through cancellation. |
| P04 | Actual front/rear/selfie camera and video | Partial, `phone.gd`, `phone_video.gd` | Silent AVI and narrow portrait optics only. MP4, audio and depth remain open. |
| P05 | Gallery and restart | 16, `phone_store.gd`, `tools/android_phone_test.py` | Recheck playback, confirmed deletion and storage recovery after restart. |
| P06 | Map, routes and consented locations | 16, `phone_map.gd`, PR #13 gesture tests | Align with loaded geography and service reachability. Voice guidance remains open. |
| P07 | LAN calls | 16, `lan_session.gd`, Android two-call receipt | Verify permission denial, hangup, background and two-device acoustics. |
| P08 | Messages and notifications | 16, `phone.gd`, `docs/LAN_05.md` | Test privacy, bounds, history and disconnect. Media transfer remains open. |
| P09 | Three optional tracks and car radio | 16, `tools/phone_music.py`, `docs/PHONE_AUDIO.md` | Check shared source, pause/volume, cultural fit and listening quality. |
| P10 | Live weather, clock and forecast | 16, `climate.gd`, `phone.gd` | Compare paused time, host clock and displayed weather against the world. |
| P11 | Settings, contacts, clock and utilities | 16, `phone_ui.gd`, `qa/phone_test.gd` | Retest saved state and real functionality. Recorder and calendar are optional. |
| P12 | Internal store | 16, `phone_store.gd`, `phone_ui.gd` | Keep install/remove local. No external installer, commerce or real VPN claims. |
| W01 | Original coast and continuous terrain | 16, `shore.gd`, `world_stream.gd`, `docs/HLOD_SEAMS_05.md` | Verify edge coverage, collision, wet sand and shore anchors at each distance. |
| W02 | One active minute per game hour, weather | 16, `climate.gd`, recorded 1,440 s soak | Recheck clouds, rain, sun, fog, lamps, host authority and paused time. |
| W03 | Three cabins and shelter | 16, `lodges.gd`, `docs/OROM_04.md` | Preserve six rooms, nine doors, physical access and rain acoustics. |
| W04 | Villages and usable homes/services | 16, `settlement.gd`, `docs/SETTLEMENT_05.md` | Nine household homes in baseline. Rebuild locally plausible interiors and test clearance. |
| W05 | Families, personality, work, memory and needs | Partial, 24 baseline people, `rural_life.gd`, `village_residents.gd` | Reconcile LR-125/126 identities and preserve one actor per identity. |
| W06 | Bed reservation and night shelter | Partial, `rural_resident.gd`, `docs/VILLAGE_RESIDENTS.md` | Bed-edge rest exists. Verify supported lying, waking, access and assignments. |
| W07 | Fishing and shared spots | Partial, `resident_activity.gd`, `docs/RESIDENT_ACTIVITIES_05.md` | Check lines, hands and swimmers. Catch and player fishing logic remain open. |
| W08 | Obstacle recovery | 16, `npc_obstacle_steering.gd`, `qa/npc_obstacles_capture.gd` | Repeat original-goal tests for all new residents, doors and stream boundaries. |
| W09 | Staffed services, food, cargo | Partial, `rural_service.gd`, `rural_delivery.gd`, `docs/RURAL_LAN_05.md` | Repeat host-time courtesy and finite-stock recovery. Keep held contracts separate. |
| W10 | Worthwhile distances | 16, `rural_layout.gd`, 1.55 km recorded trip | Recheck Highland extension and measure actual travel beyond old boundaries. |
| W11 | Elevated streams and bridges | 16, `rural_bridge.gd`, `rural_banks.gd`, `docs/RURAL_WATER.md` | Resolve PR #6 sampler deviations. Recheck dry bridge, wading and goat contact. |
| W12 | Non-glowing marks | 16, `beach_detail.gd`, `shaders/footprints.gdshader` | Preserve surface filters, actual sole pose, decay and night shading. |
| W13 | Seven birds, roost and return | Partial, `bird.gd`, 6135787 | Recheck flock, foraging, alarm, perched contacts and shared authority. |
| W14 | Farm animal needs | 16, `rural_fauna.gd`, `rural_goat.gd` | Preserve four IDs, refuge and drinking. Verify terrain, herd avoidance, sound and LAN. |
| W15 | Fish, insects and small farm life | Partial, `nature.gd`, b4b69a3 `courtyard_hens.gd` | Verify small species in normal play and LR-060 livestock households. |
| W16 | Rural transport | Partial, `rural_driver.gd`, PR #38 | Test jobs, boarding, traffic, parking and save before counting fleet. |
| W17 | Optional peaceful discoveries | Some seats, torch, radio and fishing props in 16 | Consider functional optional objects or events only after foundation. |
| W18 | Seasonal nature | Partial, `climate.gd`, `nature.gd` | Seasonal life remains open. Check time, visibility, persistence and cost. |
| A01 | Contextual audio | Partial, `audio_manager.gd`, `docs/AUDIO_QUALITY_LR005.md` | Listen for material, source, loop, occlusion, overlap and gain errors. |
| A02 | Distinct natural Tajik voices | Restricted, `tools/prepare_voices.py`, `THIRD_PARTY_NOTICES.md` | Replace single-base 121-clip noncommercial speech with consented licensed voices. |
| A03 | Pause, focus and sound ownership | Candidate b9ce5fe, `audio_manager.gd` | Replay both event orders, calls, retirement and OS interruption. |
| A04 | Pleasant listening | Open, code16 gameplay mix exists | Obtain actual listening and language review, including two-device acoustics. |
| G01 | Geography and movement ambition | Open, `3653645:docs/LR010_FOUNDATION_ACCOUNTABILITY.md` | Inspect original journeys and human contact. Preserve peaceful identity. |
| G02 | Local architecture, clothing, art and scalable presets | Partial, `model.gd`, `settings_panel.gd` | Document lawful references and validate one exemplar in each category. |
| G03 | Weather, water and horizon | Partial, `atmosphere.gd`, `shaders/water.gdshader`, d457f49 | Compare clear, fog, rain and night with matched scale and angles. |
| M01 | 30/60/120 caps and sustained 30 FPS | Caps in 16, `settings_panel.gd`, LR-022 | Test real A35 8/128, 33.33/16.67/8.33 ms budgets, heat, power and input. |
| M02 | Independent persistent FPS overlay | 16, `performance_meter.gd`, `qa/performance_meter_test.gd` | Recheck upper-left safe area, slow frames, menu, cold state and timing source. |
| M03 | Ordinary gameplay benchmark | 16, `device_benchmark.gd`, `docs/PERFORMANCE_DEVICE_05.md` | Record routes, audio, autosave, frame tails, memory and settings separately from inspection. |
| M04 | Measured optimization | 16, `world_stream.gd`, `orchard_lod.gd` | Profile work, culling, memory and draws at equal content and 60 Hz simulation. |
| M05 | Reproducible cold/warm comparisons | Partial, `tools/profile_compare.py`, ledger EM | Preserve refused pairs and separate 0.4 historical comparison. Rerun matched active scenes. |
| N01 | Offline first, optional four-peer LAN | 16, `lan_session.gd`, `tools/test_rural_lan.py` | Recheck state validation, ownership, privacy and disconnection on combined source. |
| N02 | World and private phone saves | 16, `world_save.gd`, `tools/test_world_save.py` | Test migrations, corruption, atomic fallback, loans, recovery and guest separation. |
| N03 | Consent and private data | 16, `qa/lan_microphone_lifecycle_test.gd`, `tools/check_android_permissions.py` | Verify revocation, background and explicit sharing across devices. |
| N04 | Advanced communication | Open, `docs/LAN_05.md` | Evaluate sharing, Opus/AEC, encryption and host migration without loss of privacy. |
| D01 | Verified source, signer, assets and delivery | 16, `.github/workflows/android.yml`, `tools/assemble_delivery.py` | Rebuild exact source after gates and inspect original signed artifact and media. |
| D02 | Upgrade and commercial rights | Open, `docs/ANDROID_UPGRADE_05.md`, `tools/check_development_signing.py` | Retain code16 signer and data. 0.2 signer differs. Clear speech rights before release. |
| D03 | Durable recovery | Ongoing, `docs/RECOVERY_16.md` | Preserve source, failures, raw evidence, final SHA, pending work and limits. |
| D04 | Cooperative ownership | Historical, `825b7e5:coordination/TASKS.json` | Verify handoffs, isolate overlapping paths and prevent duplicate workflows. |

## LR-001 through LR-053

Line numbers refer to [the preserved inbox](https://github.com/Khayom1/orom-game/blob/71b432dc2a74fc07db9cd170cc1ce3573877d368/LIVE_REQUESTS.md). Its lines 919–1059 record earlier replies and test summaries. The status column describes inherited evidence. The final column keeps unresolved acceptance work separate from historical messages. Prior role names do not establish current activity.

| Request | Source line | Requirement | Inherited status and evidence | Next action |
|---|---:|---|---|---|
| LR-001 | 15 | Inbox connection | Historical ACK in PR #2 and ledger | Preserve owner history and check updated blob. |
| LR-002 | 20 | Phone, stone, drift, jump and wider audit | Reopened, H04–07, V04, P03 and `docs/QUALITY_LIVE_REQUESTS.md` | Exercise moving grips, jump phases, slope grip and angles with actual input. |
| LR-003 | 40 | Correct footprint lighting and surface logic | 16, W12, `docs/FOOTPRINTS_05.md`, 20 native and 14 rendered checks | Retain sole, substrate, daylight and night fade checks. |
| LR-004 | 47 | Auto-swim and shore return | 16, H06, W11, recorded 11 main-scene checks | Retest shallow/deep, elevated river, bridge and NPC/LAN transitions. |
| LR-005 | 55 | Physics, graphics, sound and optimization | Reopened, A01–04, G02, M03, PR #14 contact sound | Match audiovisual footage and timing. Listen across all contexts. |
| LR-006 | 80 | Detour and recover | 16, W08, `docs/NPC_OBSTACLES_LR006.md`, 31 checks | Recheck new actors with parked car, moving obstacles, blocked passage removal and crowd. |
| LR-007 | 87 | Session health | Historical PR #2 ACK at 11:10 UTC on 15 December | Keep as a one-time result. |
| LR-008 | 94 | Progress and blockers | Historical PR #2 ACK at 11:17 UTC | Distinguish actual fixes from status. |
| LR-009 | 101 | Meaningful open world | Reopened, W04–18, 6fab2c4 watershed and 8c67dc9 Highland | Validate connecting travel, content density and costs beyond baseline. |
| LR-010 | 110 | Tajik culture, natural movement, sound, visuals, A35 and FPS UI | Reopened, H01–10, G01–03, M01–05, 16 Android replay | Verify interactions, visual exemplars, actual listening and sustained on-device pacing. |
| LR-011 | 157 | Lost chat and herd shutdown error | Historical PR #2 12:05 UTC, run 49526134628 failed, D03, later 16 soak passed | Preserve earlier failure and test shutdown again. |
| LR-012 | 165 | Recoverable work | Ongoing, D03 | Save verified changes, raw evidence and restart commands without secrets. |
| LR-013 | 172 | Report genuine blockers | Ongoing, PR #2 and D03 | Record concrete error, affected scope, attempted recovery and owner action only if necessary. |
| LR-014 | 178 | Durable end notice | Earlier cycle recorded, inbox line 959 | Before closure recheck inbox and record UTC, status, exact source, pending jobs and continuation. |
| LR-015 | 184 | Assess extra help | Historical, LR-016/019 and D04 | No automatic extra sessions. |
| LR-016 | 191 | Terrain and Fauna onboarding | Historical, `825b7e5:coordination/prompts/` | Keep exact code16 base, ownership and independent review. |
| LR-017 | 201 | Verify executor recovery | Historical, `docs/RECOVERY_16.md` | Recheck checkout, engine digest and lost files on recovery. |
| LR-018 | 207 | Launch readiness | Historical, D04 prompts and actual launch LR-019 | Preserve instructions. |
| LR-019 | 212 | Owner launched both helpers | Historical, PRs #3 and #4, D04 | Keep separate claims and receipts. |
| LR-020 | 219 | Two-way coordination | Historical, `825b7e5:coordination/COMMUNICATION.md` | Preserve task IDs, ACKs and explicit scope transfers. |
| LR-021 | 228 | Order work and freeze handoffs | One follow-on limit superseded by LR-027/028 | Keep verified dependencies and unresolved failures. |
| LR-022 | 237 | Owner reports 10–20 FPS in fog/villages | Reopened, M01–05, PR #12 improved loading readiness only | Match fog/clear, open/dense and walking/driving transitions with audio and saves. Test A35. |
| LR-023 | 247 | Evidence-led performance autonomy | Ongoing, LR-022 and `device_benchmark.gd` | Optimize measured bottlenecks without changing simulation or removing content. |
| LR-024 | 254 | Commercial quality before missions | Reopened, A02, D02, asset notices | Fix licensing, motion, stability and device gaps before optional entertainment or sale. |
| LR-025 | 261 | Account for LR-010 and sequence expansion | Partial, G01 accountability report at 3653645 | Show remaining costs, art and gameplay defects. Retain substantial connected expansion. |
| LR-026 | 269 | Owner absence | Historical, superseded by LR-029 | Ask only for essential decisions. |
| LR-027 | 275 | Three substantial tasks per legacy helper | Historical portfolios, `825b7e5:coordination/TASKS.json` | Preserve terrain PRs #3/#6/#7 and fauna #4/#8/#9, reconcile with newer fixes. |
| LR-028 | 283 | Lead portfolio and full coverage | Ongoing, original 68 items at 3653645 | Preserve performance, foundation, delivery and all held work across handoffs. |
| LR-029 | 291 | Owner returns | Historical PR #2 dated update | Keep support requests specific. |
| LR-030 | 295 | Team liveness | Historical, PR #2 CONT-TERRAIN-001 and CONT-FAUNA-001 | Require current evidence before treating any prior session as active or stopped. |
| LR-031 | 299 | Resume and fulfill all outstanding work | Reopened, d5629e8 reviewed PRs #12–14, 6fab2c4 broader staging | Reconcile branches and rerun combined gameplay, save, LAN and Android gates. |
| LR-032 | 311 | Qualified parallel workers | Historical four-worker record at inbox line 962 | Later LR-035, LR-116 and Codex directive govern capacity and configuration. |
| LR-033 | 319 | Fresh GitHub check before stopping | Continuing obligation, earlier comparison at line 963 | Compare latest ref and blob, process changes and record disposition before closure. |
| LR-034 | 327 | Studio-quality implementation and mobile performance | Reopened, 6fab2c4 scoped evidence, A01–04 and M01–05 | Compare demanding art, physics, audio, memory and stability against 16. |
| LR-035 | 338 | No arbitrary worker cap | Historical at line 965 | Keep only useful, supported independent scopes within actual limits. |
| LR-036 | 346 | Persist attributable status changes | Historical JARVIS-specific write authority, line 966 | Keep Codex ledger separate and preserve owner wording and history. |
| LR-037 | 355 | Actual evidence and model configuration | Historical JARVIS gate, lines 968/974 and LR-116 | Follow successor directive. Disclose unverified settings and preserve failed tests. |
| LR-038 | 363 | Readiness verdict | Reopened, lines 983/997, M01, D02, A04 | OROM remains unfinished. Verify art, gameplay, sound, stability and device gates. |
| LR-039 | 371 | Visible wildlife, domestic species and birds | Partial, W13–15, 6135787 sparrows, b4b69a3 hens | Check habitat, movement, contact, sound, authority, population and ordinary play. |
| LR-040 | 379 | Distinct vehicle dynamics and credible sources | Partial, f432e11 wagon, 343c689 damper originally 14/16 per line 985 | Reconcile later suspension work and LR-129. Instrument acceleration, friction, braking and impacts. |
| LR-041 | 388 | Authentic inhabited world, props, streaming and reliability | Partial, W01–18 and 8c67dc9 `qa/highland_walk_test.gd` | Match references, density, vegetation, contacts, bridges, streaming and mobile cost. |
| LR-042 | 400 | Preserve signed 15 December game and address apparent shrinkage | Partial, 1af31a7 `tools/check_lr042_reference.py`, d457f49 visual report | Preserve original ZIP. Compare meaningful traversal and matching optics. Highland adds 128 m of envelope only until tested. |
| LR-043 | 410 | Continue substantive work and protect recovery | Ongoing, D03, successor LR-131 | Resume at the next unresolved gate within supported limits. |
| LR-044 | 418 | Animals absent to player | Candidate 37465aa `docs/PLAYABLE-FAUNA-LR044.md`, herd 1,421.94 m from spawn, ducks and map target | Check actual spawn pixels, route, exported assets and ordinary signed play. |
| LR-045 | 425 | Retain open tasks and real blockers | Historical status correction at line 1003 | Keep failed attempts, evidence and concrete recovery steps. |
| LR-046 | 433 | Visible vehicle improvements | Candidate bf95adf `vehicle_directory.gd`, V07 | Verify discovery, permission, handling differences and export across playable types. |
| LR-047 | 440 | Enforced regression safeguards | Candidate e9421b6 `tools/orom_integration_preflight.py` | Review worker paths, base and overlaps. Run independent combined checks before promotion. |
| LR-048 | 449 | 21+ cars across seven types | Candidate f5a17e6 `fleet_parking_catalog.gd` and `fleet_parking_stream.gd`, four legacy plus 17 offline bays | Reconcile later 24-slot/eight-model target, cold spikes, ownership, saves, LAN and drivable counts. |
| LR-049 | 457 | 40 persistent families of 3–6 | Partial, a95396c `docs/evidence/lr049-npc-combined/`, 159 roster rows and 11 linked homes in that draft | Reconcile LR-125/126, beds, routes, aged models, offline pilot, persistence and LAN. Validate actual occupancy. |
| LR-050 | 466 | Split independent specialist work | Historical assignment record line 1019 | Coordinate shared paths and report real progress separately from queued work. |
| LR-051 | 473 | Actual capacity and utilization | Historical record line 1021, six worker slots then | Disclose present capacity and counts independently. |
| LR-052 | 479 | Second environment offer | Historical response line 1023 | Preserve access and credential boundaries. |
| LR-053 | 485 | Coordinate independent asset work | Setup recorded lines 1025–1058, a930c75 `assets/rural/reference_pack_lr053/` | Review provenance and rendering before any promotion, subject to LR-131. |
