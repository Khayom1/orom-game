# LR-121 A · Native camera transition and clearance lab

This isolated Godot project extends the native mobile work without touching
the touch router, context policy, or stock camera. Three local view modes share
an intent state machine and a read-only geometry mock. No stock level, input
settings, camera, real handset sensor, saved data or external service is used.
All geometry and code are original to this fixture.

## Run

From the repository root with an existing local Godot executable:

    godot --path tools/jarvis4/lr121-a-camera-transitions
    python3 tests/jarvis4/lr121-a-camera-transitions/run_native.py --godot godot
    sha256sum -c docs/evidence/jarvis4/lr121-a-camera-transitions/SHA256SUMS

The runner boots the actual project entry, then launches the GDScript suite
against an isolated temporary copy. It does not fetch engine builds or leave
editor/import caches in the repository.

In the Tajik lab, choose **Назари аввал** (first person), **Назари сеюм**
(third person) or **Телефон** (simulated phone view). **Бозгашт** returns from
the phone to the preceding camera. The phone marker represents a local
viewport, not a physical camera, photo capture or gallery. **Монеаи дигар**
cycles open space, wall, tight corridor, low ceiling and occupied origin.
Turning off phone access invalidates an opening request and immediately closes
an active phone view.

## Contracts and limits

- The state machine accepts monotonically increasing local request serials.
  A newer valid intent replaces the pending one, including a no-op or a
  policy denial. Only the current pending serial can commit; stale, repeated,
  future-without-request and invalid serials have no side effects. Returning
  from the phone preserves the preceding first/third-person mode. The
  runtime shell cuts to the checked pose rather than tweening through space.
- Each checked pose first sweeps the eye offset. Requested third person then
  sweeps its boom. The mock copies up to 24 bounded axis-aligned boxes and
  expands each by the camera radius, a conservative approximation around
  corners. It returns the first bounded collision distance, and the solver
  applies clearance before the hit. A short but valid boom falls back to the
  checked first-person eye without changing the requested mode. An occupied
  start, insufficient eye clearance, or malformed probe blocks the view
  without reusing a retained camera pose. Clearing the obstacle restores the
  requested mode without accepting a stale transition.
- The adapter owns only the fixture's Camera3D and masks it when placement is
  invalid. A production camera must independently check real colliders,
  layers, player geometry, near-plane/viewport bounds, motion between frames,
  and permission at the real consumer. This arithmetic mock is not a mesh
  collision or render proof and does not define a stock/J2 camera API.

Godot 4.6 API references: [Camera3D](https://docs.godotengine.org/en/4.6/classes/class_camera3d.html),
[AABB](https://docs.godotengine.org/en/4.6/classes/class_aabb.html), and
[Node3D transforms](https://docs.godotengine.org/en/4.6/classes/class_node3d.html).

## Observed and held

The installed **Godot 4.8.stable.official.6b1d9928d** passed the actual project
boot and **67** GDScript checks. They exercise local transition receipts,
geometry/refusal controls, a comparison against Godot's AABB segment query
using up to 640 deterministic segments, and the loaded native scene's button
signals, transforms, FOV, camera deactivation and fallback/recovery. The
button events are synthetic native-engine inputs; no physical device was used.
Twenty corrective controls check ten malformed probe receipts at both the eye
and the third-person boom. They reproduced runtime comparison errors with
non-boolean status before the fix. With explicit type checks, both paths return
their blocked status and no stale pose instead.

Exact Godot **4.6.3** execution, GPU/rendered behavior, real collision layers,
physical phone/A35 behavior, live integration and performance remain
unverified. No APK, CI, protected merge, release or paid resource use.
