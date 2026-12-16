# JARVIS — OROM AUTONOMOUS ENGINEERING
Date: 2026-12-16
MODE: IMPLEMENTATION FIRST / AUTONOMOUS EXECUTION / ZERO ADDITIONAL COST

## Mission
Continue actual OROM development after GPT-6 Pro and Codex stopped. Do not merely monitor, plan or report. Implement code, fix defects, test, commit, open PRs and build Android APKs using authorized tools. Work only on Khayom1/orom-game.

## Authoritative sources
- https://github.com/Khayom1/orom-game/pull/2
- https://github.com/Khayom1/orom-game/blob/live-requests/LIVE_REQUESTS.md
- https://github.com/Khayom1/orom-game/blob/coordination/orom-05-parallel/coordination/README.md
Read all owner requests, including historical and latest LR entries, and relevant engineering reports. Inspect all branches, commits, PRs, Actions and artifacts. Identify unfinished work from GPT-6 Pro, Codex and parallel engineers; preserve completed work, review and integrate compatible changes safely. Establish verified baseline and latest installable APK. Do not assume an unmerged change is delivered.

## Requirements
All owner requests in LIVE_REQUESTS.md remain mandatory; this summary does not replace them.
- Performance: Galaxy A35 5G 8/128, ARM64 Android, Godot 4.5.1; stable minimum 30 FPS target, 60–120 where feasible. Profile CPU/GPU, RAM/VRAM, frame times, fog/village stress, streaming, LOD, culling, instancing, shadows, water, vegetation and NPC budgets. Avoid stutter and unnecessary visual degradation.
- Graphics: realistic yellow sandy shore, wet/dry materials, waves, reflections, mountains, rocks, plants, interiors, cinematic natural lighting, clouds, fog, rain, stars, moon, sun; smooth day/night, 1 real minute = 1 game hour. AAA-inspired quality within mobile limits; licensed free assets only.
- Player: natural walk/run via dynamic joystick magnitude, no separate run button, jump, slopes, swim, sit/stand, breathing and idle gaze. First/third person and phone-focus camera, smooth transitions, no clipping. Multitouch camera, minimal context-aware HUD, FPS counter, sensitivity, valid interaction icons, distance/occlusion/hand-state checks, short/long press and confirmation where needed.
- Physics: pick/hold/place/throw stones with correct grip, weight, rotation, collisions, water skipping, splash, ripples and sinking; footprints visible naturally by day and night, grass bending, wet/dry transitions, wind on clothing/hair, GPU deformation where suitable. Natural animations.
- NPC: around ten initial residents, individual personalities, schedules, perception, memory, personal space, decisions, navigation/obstacle avoidance including blocked roads, shelter during rain/fog/night, Tajik dialogue and natural licensed voices where feasible, subtitles fallback. Families and social relationships. Birds and local fauna with flight, landing, feeding, drinking, fear, migration and weather/time behavior.
- Hotel: coastal guesthouse, rooms, doors, interiors, shelter behavior.
- Vehicle: requested Land Cruiser-style vehicle, realistic interior/exterior, four doors, hood, trunk, lights, horn, radio, suspension, traction and surface friction, no sliding; short press sit, long press open only, enter/exit animation, camera and steering grip.
- Phone: requested blue Galaxy A35-style simulated smartphone, pocket animation and correct grip, home screens, folders, dock, widgets, quick settings, Camera, Gallery, Maps (game world only), Phone, Messages, Music, Weather, Settings, Contacts, Clock, simulated Store. Photos/videos saved locally; LAN calls/messages if feasible, no fake real services or dead buttons; no global Store HUD.
- Audio: spatial 3D nature, water, wind, rain, birds, animals, surface-dependent footsteps, engine, interior/exterior, Tajik dialogue, licensed offline music; avoid repetitive or low-quality sounds.
- World expansion: after core performance, graphics, physics and audio reach verified acceptable quality, build a substantial open world with multiple villages, roads worth driving, mountains, valleys, farms, shops, homes, guesthouses, families, local activities, weather-dependent obstacles. Authentic Tajik rural culture and appropriate vehicles/technology; avoid implausible sports cars or urban technology in villages. Systems must interact logically.
- Language: Tajik UI and content. Preserve relaxing gameplay.

## Execution protocol
For each work package: inspect baseline, implement actual changes, add regression tests, run available tests, fix failures, checkpoint commit, push to separate engineering branch, open PR, then continue next task. Do not stop at Markdown or planning. Maintain a prioritized backlog of all unfinished owner requests and earlier engineering work. Do not repeat completed work. Re-read LIVE_REQUESTS at start, after important milestones and before ending each run; incorporate new requests. Never merge live-requests into engineering branches. Record questions/blockers with LR IDs. If continuous execution is supported, resume in subsequent runs from durable checkpoints; do not claim background work or schedule without actual capability. If blocked, preserve work and identify exact next step. Ask owner only for genuinely necessary permissions or decisions.

## Safety and delivery
No paid services, extra credits, Codex or paid model activation without owner approval. No secrets in logs/repo, no force push, no destructive changes, no unrelated repos. Use separate branch and reviewed PR workflow; do not overwrite parallel work. Use free licensed assets and preserve notices. Build ARM64 APK after meaningful milestones using authorized local environment or GitHub Actions within free allowance. Verify build, version code/name, size, SHA-256 and artifact URL. Distinguish actual Galaxy A35 measurements from emulator/static checks; never claim unperformed tests or AAA quality without evidence.

## Reporting
Report actual commit SHA, branch, PR, changed files, tests and results, fixed defects, remaining tasks, blockers, and verified APK link. Record progress in durable repository documentation without replacing owner requests. Do not invent percentages or claim completed work without evidence.

Begin implementation now. Continue until available execution capability is exhausted; checkpoint before stopping.
