# OROM engineering checkpoint — 2026-12-14

Base: `84eb4cea51818f897d47fd73f58ed560af9a02db`, PR #2, `feature/orom-sarband`.

## Movement root cause and correction

The saved game had a fixed Camera3D and mouse-emulated pointer rotation, no player body, joystick or collidable terrain. There was no Android movement path to repair. Added a feet-origin CharacterBody3D, acceleration, floor snap, slope handling, buffered jump, walk/run, shallow water movement and swimming state. Ground now has triangle collision. The spring arm protects the camera from world collision; viewpoint transitions are smoothed.

TouchControls owns distinct movement/camera/action finger IDs and ignores emulated mouse input. Release, cancellation, focus loss and resize reset input. Touch actions, keyboard and mouse all feed the same controller. Settings have been moved off the normal HUD. Tajik HUD context labels and menu text replace the English controls.

## Evidence at this checkpoint

`qa/movement_test.gd` dispatches actual InputEventScreenTouch, InputEventScreenDrag and InputEventKey events, waits for physics, and measures world-space position rather than changing controller variables directly. Godot 4.7.2 headless: 15/15 checks pass (body movement 1.78m, simultaneous look and movement, independent release, third-finger jump, stop, wall collision, walk/run, focus reset, both cameras, sit/stand and both slope directions). It writes `build/movement.json`. Main script also passes Godot parse checking.

This evidence is Linux engine physics, not Galaxy A35 performance or physical Android touch validation. APK rebuild, graphical review, licensed human character, contextual interaction, NPC and wildlife integration are in progress. Main remains unchanged.

## Continuation

Run `godot --headless --path . --script res://qa/movement_test.gd` then the full game smoke and rendered review. The existing official Poly Haven asset pipeline is preserved. Temporary local visual sources recovered from the previous APK are for local rendering only; CI still fetches and verifies the original sources.
