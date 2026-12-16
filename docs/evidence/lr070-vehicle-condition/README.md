# LR-070 · Isolated visual scuff response to observed game contact

**Source checkpoint only. Native verification pending.** Exact stock
review base [#30 `e9421b6f6cc0d0ed65f31fcba5396abb15728cd9`](https://github.com/Khayom1/orom-game/pull/30).
This is a small original cosmetic prototype, not deformation,
parity with BeamNG, or a finished damage system. It does not change:
forces, collision geometry, grip, steering, chassis, health, seats,
default spawns, vehicles, save files, LAN, APK or production.

## Gameplay-only state contract

- A local authoritative simulation caller may supply a bounded batch of
  already observed native contacts with its monotonic simulation stamp.
  Each carries a short-lived collider slot and encounter ID, original
  encounter onset, normalized local face point, inward-facing local
  normal, world-vertical normal projection, and bounded motion/solver
  impulse presentation signals. These are temporary, fixture-calibrated
  signals, not real safety values or a vehicle damage estimate. The
  adapter is neither an authority provider nor a contact detector. There
  are no force, body, SceneTree, wall-clock, archive or network calls.
- Ground/roof/undercarriage contacts, unmatched face normals, low-motion
  and low-impulse observations, replay, malformed rows and non-authority
  do not mark paint. The strongest eligible same-collider report wins
  with deterministic stable ties instead of accumulating manifold points.
  Previously observed encounters and short repeat bursts cannot build
  marks repeatedly. Old encounter memory expires without unbounded or
  persistent per-body identity state.
- Four bounded disposable material bands, not physical outcomes. Preview
  reads a zone's stable color/roughness/visibility, or clears atomically
  with an authoritative reset. Surviving observations from before reset
  cannot repopulate it. Skin/hull, dynamic body and actual game vehicle
  registration remain untouched. Nothing is automatically activated.
- An eventual game integrator must independently establish truthful
  normalized observations and budget contact reporting. Scope is one
  record reducer; per call at most eight contact rows, at most 24 recent
  collider entries; levels clamp to five. No handset FPS inference.

## Native test plan in this source

The original native Godot contact-state and impulse APIs are used on
simple isolated capsule-bodied props with an original preview mesh, not
stock vehicle models. Two equal, independent lanes step the same real
rigid bodies and finite walls under the same solver. One receives cosmetic
observations and the other is only a control. The comparison checks the
same trajectory, velocity, rotation, physical shape and solver contacts,
then checks real MeshInstance visibility and changed StandardMaterial
alpha/roughness. An explicit reset must hide the mark without body
motion. Real parked support and low-energy tap controls must show actual
contacts without cosmetic activation. A headless pass would establish
real contact and material state only, not rendered pixels, perceived
damage quality, drive dynamics or Galaxy A35 behavior.

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path /path/to/exact-checkout --script res://qa/lr070_vehicle_condition_test.gd
```

Only these added two GDScript files and the exact tracked project config
are needed; use original pinned official 4.6.3 and fresh isolated HOME/XDG.
The fixture writes only its own `user://lr070-vehicle-condition.json`.
No new imported resources, world load, customer/personal data, or actual
vehicles are used.

[Godot 4.6 direct contact and impulse API](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html#class-physicsdirectbodystate3d-method-get-contact-impulse),
[RigidBody3D reporting requirements](https://docs.godotengine.org/en/4.6/classes/class_rigidbody3d.html#class-rigidbody3d-property-max-contacts-reported)
and [StandardMaterial3D](https://docs.godotengine.org/en/4.6/classes/class_standardmaterial3d.html).
No code, assets or parameters from commercial vehicles/games used.
