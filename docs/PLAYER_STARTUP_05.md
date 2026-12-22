# First-frame camera and character correction

## Actual observation and cause

Reviewing the real LR-006 observer movie exposed two detached player arms in
its first frame, before the observer camera was staged. The same defect was
then reproduced in an ordinary cold main scene, without a staged player pose.
It was a camera initialization race rather than a missing character asset.

`Player._ready` created a 3.5 m SpringArm but left its new camera at local z=0.
The first player physics tick measured that zero distance and enabled the
First Person arm skin while making the complete body shadow-only. SpringArm
then moved the camera to 3.5 m before the first draw. The image therefore showed
only arms from a third-person distance. The next tick restored the body, which
explains why ordinary warmed-up screenshot tests missed the fault.

The actual BEFORE trace records third-person intent, a 3.500001 m camera
distance at the first completed frame, visible FP arms and body shadow mode3.
The first PNG visibly reproduces the detached arms. This is a successful defect
reproduction, not a successful release test.

## Fix and verification

The camera starts at `spring_arm.spring_length` before becoming current. This
only initializes the intended third-person offset; ongoing spring collision,
camera smoothing, real First/Third Person input and the evaluated character
skin keep their existing behaviour. No body mesh, shader or collision mask is
hidden or disabled to conceal the symptom.

- `qa/player_startup_test.gd` passes **8 native checks** in the complete scene.
- The identical Mobile/Vulkan AFTER capture passes **9 checks** and saves four
  actual viewport images: first frame, settled view, First Person and return.
- The first drawn AFTER frame shows the complete character with FP proxies
  hidden and full-body shadow mode1. Both initial and first-frame distances are
  3.5 m. The ordinary C-key transitions still enter and leave First Person.
- Relevant source hashes before/after match. The official Godot4.6.3 executable
  hash remains `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.

Root independently inspected the BEFORE/AFTER first-frame PNGs and the real
First Person view. This accepts the specific cold-start rendering correction;
it does not certify every animation or physical-device frame time.

The required CI marker is `OROM_PLAYER_STARTUP_OK`. Native output is
`build/player-startup-native.json`; rendered output is
`build/player-startup-render.json`, with corresponding raw logs and
`build/player-startup-after-*.png`. The separate BEFORE record is
`build/player-startup-before-render.json` and the four `before` PNGs.
Final CI must recapture the combined published source for APK delivery.

No third-party asset, dependency, permission, external service or cost was added.
