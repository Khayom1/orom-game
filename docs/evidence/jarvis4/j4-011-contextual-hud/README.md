# J4-011 contextual mobile HUD

Standalone original prototype plus synthetic regression harness. Positioning tests use a stage below a 70px header, four portrait/landscape sizes and two safe-area cases. Ownership tests cover joystick, camera, jump and interaction simultaneously, exclusive ownership, context changes, cancellation, and drag crossing. Not physical multi-touch or game integration. The baseline touch model is read-only at b4b69a392ca76e466fcdce5cdce02d6bed38a5a1, game/touch_controls.gd lines 113–153 and 174–198. UI modes are fixtures, not new gameplay bindings. No external packages.

Run `node --test tests/jarvis4/j4-011-contextual-hud/test_hud.mjs`; serve the tools/jarvis4/j4-011-contextual-hud directory locally for an interactive standalone preview.
