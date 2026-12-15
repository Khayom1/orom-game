# OROM — LIVE_REQUESTS

This file is the owner-managed live request inbox for the ongoing OROM engineering session.

- Repository: Khayom1/orom-game
- Branch: live-requests
- File: LIVE_REQUESTS.md
- Read the latest branch version at engineering checkpoints and before finishing, as requested by the owner in the main chat. Do not rely on a cached copy or an old commit SHA.
- Acknowledge newly read request IDs in the main chat; keep existing engineering work intact. Do not merge this inbox branch into development branches.
- Follow the owner’s existing authorization, safety, cost and engineering constraints. Mark work complete only after actual verification. Do not treat an inbox edit as permission to bypass required approvals.
- The owner adds new requests below using a unique ID. Preserve completed history; do not overwrite owner requests.

## Requests

### LR-001 — Live inbox connection test
- Status: NEW
- Request: In the main chat, confirm that you successfully read this exact file from the live-requests branch and acknowledge LR-001. Continue the existing OROM engineering work. This request requires no game code changes.
- Acceptance: Main chat explicitly confirms LR-001 and the inbox location.

### LR-002 — Gameplay realism, animation quality and proactive defect correction
- Status: NEW
- Reported: 2026-12-15
- Owner request: Implement and verify fixes for the following observed defects in the current playable OROM game. These observations are a starting point, not the limit of the task.

1. **Phone handling:** The character holds the phone incorrectly. Correct hand attachment, grip, orientation, finger/wrist/arm posture, viewing angle, and transitions into/out of phone use. Prevent clipping, floating, and unnatural poses.
2. **Vehicle physics:** The car slides unrealistically on its own. Investigate the actual causes and correct unintended drift, coasting, traction, braking, steering, and stationary behavior on level ground and slopes. Preserve physically plausible inertia and surface/weather-dependent grip; do not merely freeze the vehicle or hide the symptom.
3. **Stone handling:** The stone is held incorrectly. Correct hand grip, attachment, scale/position/orientation, pickup/carry/throw/release transitions, and visual alignment with the hand. Prevent clipping and floating; ensure release and trajectory remain consistent.
4. **Jump animation:** Replace the ugly, illogical jump with a natural, purposeful animation and movement system. Review anticipation, takeoff, airborne pose, trajectory, landing, recovery, and transitions to idle/walk/run. Synchronize visual motion with actual physics and ground contact; remove abrupt snapping or implausible limb motion.

**Mandatory broader gameplay quality audit:** Independently inspect the entire currently implemented playable experience for comparable visual, physical, behavioral, interaction, animation, and logic defects. Review locomotion and animation transitions, hand-held items and attachments, interactions with objects and terrain, vehicles, collisions, NPC behavior where implemented, environmental responses, and consistency between rendering, sound, physics, and game state. Discover and correct additional related defects rather than waiting for the owner to enumerate them. Prioritize visible, reproducible defects and root causes; avoid unrelated speculative feature expansion.

**Execution and acceptance criteria:**
- Acknowledge LR-002 in the main chat upon reading the latest inbox version. Integrate it into ongoing engineering work without abandoning previously started tasks.
- Reproduce the reported defects, implement durable fixes in the development branch, and test actual gameplay before and after where possible.
- Inspect rendered gameplay and animations at useful camera angles and across relevant movement/interaction states. Test vehicles at rest, during driving/braking/turning and on slopes or differing surfaces where available. Add or update meaningful regression tests for reproducible failures.
- Conduct a broader hands-on gameplay review, correct other discovered defects, and run relevant builds and regression tests. Report the additional defects found and their fixes, along with concrete test evidence and any remaining limitations.
- Do not claim visual quality or playability is verified solely because code compiles or automated tests pass. If a visual/runtime check cannot be performed, explicitly disclose it and leave the corresponding verification incomplete.
- Do not mark LR-002 complete until implementation and actual verification support completion. Preserve the ongoing engineering branch and the separate inbox branch.

### LR-003 — Correct footprint rendering and surface logic
- Status: NEW
- Reported: 2026-12-15
- Owner observation: Footprints are visually incorrect: they appear only at night and resemble light glowing upward from the ground rather than actual footprints.
- Request: Investigate and fix the root cause of the footprint rendering and spawning behavior. Ensure footprints look natural in daylight and at night, respond correctly to lighting and surface materials, and do not emit unintended light. Spawn footprints at actual foot-ground contact where the terrain logically retains marks (for example mud, snow, or sand where implemented); avoid permanent marks on unsuitable surfaces. Correct orientation, placement, depth or decal appearance, lifetime/fading, and any floating, clipping, or rendering artifacts. Do not merely hide the existing effect at night.
- Acceptance: Acknowledge LR-003 in the main chat independently of LR-002. Verify actual rendered gameplay in daytime and nighttime and on relevant terrain/weather conditions, including walk/run foot contact and footprint persistence/fading. Add regression coverage where practical and report concrete test evidence and any unverified checks. Integrate this request with the LR-002 gameplay quality audit without abandoning existing tasks. Mark complete only after implementation and verification.

### LR-004 — Real swimming and automatic water locomotion transitions
- Status: NEW
- Reported: 2026-12-15
- Owner observation: Water gameplay is currently incorrect: the character merely walks in water instead of actually swimming. The character should automatically transition into swimming upon entering sufficiently deep water, without requiring a separate manual mode switch.
- Request: Implement and correct actual controllable swimming as an integral part of character locomotion. Preserve natural wading only in genuinely shallow water where the character can stand. As the character enters water deep enough to swim (choose and calibrate a physically plausible immersion threshold relative to the character and local water surface), automatically and smoothly transition from land movement/wading to swimming; do not wait until the character is fully submerged. On returning to shallow water or dry land, automatically transition back to wading/walking with natural ground contact. Use local water depth, terrain height and character immersion, not a fixed world altitude; avoid unstable repeated transitions at the water boundary.
- Swimming must be actual water locomotion, not walking on the bottom or a cosmetic animation overlay. Implement or repair buoyancy, body position near the surface, natural coordinated arm/leg swimming strokes, idle floating/treading water, movement input and speed, turning, and entry/exit animations as appropriate to the existing game. Keep physics, animation, camera, collisions, water contact, splashes/ripples and sound consistent. Prevent walking animations in deep water, standing on invisible surfaces, floating above water, sinking unnaturally, clipping, teleporting, or abrupt pose changes. Maintain correct dry bridge behavior and water detection underneath bridges.
- Acceptance: Acknowledge LR-004 separately in the main chat. Reproduce the owner's observation, correct its root causes, and verify real rendered gameplay by entering water from a shore, wading, automatically transitioning to swimming, swimming and turning under player control, stopping/idle in water, and returning to land. Test shallow and deep water, variable terrain and water elevations, boundary transitions and existing river/lake/bridge scenarios where implemented. Add meaningful regression tests and report concrete runtime/visual evidence and any outstanding limitations. Do not claim completion from compilation alone. Integrate this with the broader quality audit and retain all previously started work.

### LR-005 — Premium gameplay quality: physics, graphics and sound without sacrificing optimization
- Status: NEW
- Reported: 2026-12-15
- Owner observation: The current quality of physics, graphics and sound is unsatisfactory. Some sounds are incorrect for the situation, unpleasant, unnatural or low quality. OROM must feel like a polished, genuinely relaxing game rather than a collection of partially implemented features.
- Priority: Treat player-perceived quality as a central product requirement, not an optional final polish pass. Preserve all existing working systems and ongoing LR-002 through LR-004 work. Prioritize real improvements to the playable experience over adding more superficial features, producing commits, or writing documentation.

**Physics and animation**
- Audit actual gameplay throughout the existing world. Improve locomotion, acceleration/deceleration, jumping, swimming, hand/object contact, carrying/throwing, collision response, ground alignment, vehicle weight/traction/suspension/braking, NPC movement, animal behavior and interactions with terrain and water wherever relevant. Remove visible jitter, unnatural sliding, clipping, floating, teleporting, broken transitions and other physically implausible behavior. Coordinate physics and animation instead of hiding defects with visual effects or artificial constraints. Preserve responsive, comfortable mobile controls.

**Graphics and visual direction**
- Raise the artistic and technical quality of the actual rendered game: terrain and natural vegetation, water and shores, lighting/shadows, day/night and weather, buildings/interiors, characters, animals, vehicles, props, materials, textures, scale, contact shadows, animation and coherent environmental detail. Correct inconsistent colors/materials, repetitive or visibly low-quality assets, obvious seams, visual artifacts and distracting pop-in. Maintain a coherent, beautiful, peaceful rural atmosphere and believable local context. Do not equate realism with gratuitous expensive effects, oversaturation, bloom or high polygon counts. Improve the presentation substantially through art direction, appropriate asset quality and rendering techniques that are viable on mobile. Respect existing licenses and zero-additional-cost constraints.

**Sound — mandatory comprehensive listening and repair**
- Independently audit the full soundscape and every currently implemented audio category in context: walking/running and surfaces, jumps/landings, swimming and splashes, water/streams, wind/rain, birds/animals, vehicle engine RPM/load/gear behavior, tyres/brakes/horns, doors, objects, interiors/exteriors, NPC voices, phone/UI and music where applicable. Identify which recordings, synthesis, effects, triggering or mixing cause unpleasant or contextually wrong sounds; fix their root causes. Replace or improve harsh, artificial, noisy, distorted, repetitive or inappropriate clips with legally usable high-quality assets or properly authored audio. Do not simply mute defective effects.
- Make each sound follow its real source, distance, direction, physical state, material, speed, weather, time of day and surroundings where meaningful. Correct footsteps on mismatched surfaces, repeated/overlapping events, abrupt loop seams, clicks/pops, clipping, excessive loudness, unrealistic spatial attenuation and sudden volume changes. Balance sound buses, use smooth fades/transitions and appropriate variations, and maintain comfortable dynamic range and clear speech without burying natural ambience. Silence and restrained ambience are preferable to excessive constant noise. Preserve user volume controls, offline operation and explicit microphone consent. The overall listening experience must be natural, pleasant and calming.
- Listen to genuine engine-generated audio captures or use a supported audio playback/review workflow if available. Inspect representative gameplay audiovisual sequences before and after. Waveforms, nonzero RMS, asset presence and automated assertions alone cannot establish subjective sound quality. If actual listening is unavailable, disclose that limitation and leave auditory acceptance pending rather than claiming it sounds good.

**Optimization is a hard constraint**
- Establish a source-bound baseline and compare equivalent gameplay scenarios and settings before/after. Preserve or improve mobile performance, frame pacing, input latency, memory usage, loading/streaming, resource lifetime and audio CPU/memory budgets. Use profiling to guide appropriate LOD/HLOD, culling, batching/instancing, texture/audio compression, streaming, asset reuse, sensible lighting/shadow budgets, audio voice limits and quality presets where appropriate. Maintain meaningful high-quality settings as well as efficient lower settings; do not achieve performance simply by deleting world content, disabling important audio/visual/physical behavior, reducing quality indiscriminately, changing measurement conditions or weakening tests. Address measured regressions and disclose remaining tradeoffs.
- Validate exact-source Android ARM64 export, actual gameplay on available Android/emulator environments, native renders and audio evidence, representative village/road/shore/interior scenarios, day/night and weather, and longer sessions. Record frame-time distribution (including p95), FPS, memory and loading/streaming behavior under matched conditions. Distinguish emulator/software-renderer results from physical-device results; do not claim real phone FPS, battery or thermal behavior without physical-device evidence. Keep existing controls, persistence, offline and LAN regression gates intact.

**Execution and acceptance**
- Acknowledge LR-005 in the main chat. Integrate it into the current work without abandoning earlier tasks. Perform a full hands-on audit, implement substantial actual fixes in the engineering branch, and repeat review and testing after changes. Provide specific before/after examples and source-bound rendered screenshots/video, real mixed audio captures, profiling and regression evidence. State honestly what was actually seen/heard/tested, what improved, what remains unsatisfactory and what could not be verified.
- Judge completion by demonstrably improved player-facing physics, visual presentation, sound quality and retained optimization, not commit count, asset count, code compilation, written claims or superficial screenshots. Do not declare the game or LR-005 fully accepted while essential visual, auditory, runtime or performance checks remain unverified.

## New request format

Use the next unused ID, a short title, Status: NEW, a precise request, and acceptance criteria. 
