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

## New request format

Use the next unused ID, a short title, Status: NEW, a precise request, and acceptance criteria. 
