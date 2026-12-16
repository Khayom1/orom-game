# LR-070 · Sarband axle support accounting: independent stock witness

**Stock observer source, native result pending. No production fix in this
checkpoint.** Base [#30 `e9421b6`](https://github.com/Khayom1/orom-game/pull/30).
Stock `game/vehicle.gd`, original chassis geometry, #16/#48 rough result,
other vehicle classes, traction curves, controls, parking, safety settings,
networking, and all existing tests are unchanged.

## Narrow mechanism and falsifiable result

At stock lines 465–487 each suspension ray contributes an axial
compressive force capped per wheel; the tangent-force circle is computed
from that original force projected onto the road normal. The separately
applied anti-roll pair at lines 491–496 subtracts/adds the stroke-based
signed transfer **after** computing each tyre's traction limit. The total
axle support does not change, but the simplified external upward support
at one contact can become negative while its stock friction circle still
uses the positive pre-transfer wheel load. This is an inconsistency in
OROM's single-rigidbody/raycast model, not a claim that suspension parts
on a real vehicle cannot exert tensile internal forces.

For example only, 0.32m vs 0.075m supplies a signed 2205N demand.
If the real dampers leave 300N and 2200N before bar transfer in that tick,
the stock equation yields -1905N and 4405N after transfer and still
allows some tangent force at the negative-support contact. Algebra alone
cannot establish actual engine reachability. This is a different
question from the prior symmetric jounce and finite wheel geometry
observations. The experiment must retain failure if the required native
diagonal sample is absent.

## Three original native controls

1. Full authoritative 2600kg Sarband with its real loaded GLB, four
   wheels, and occupied seat through the actual driver API. Real,
   finite staggered wheel pads form two mirrored diagonal profiles. A
   **single disclosed initial** up/roll/forward body state reproduces
   a rebound-like onset, then real control/forces operate without any
   pose or velocity assignment. The small passive subclass samples
   exactly the four actual engine queries immediately before the stock
   integrator and verifies contacts/stroke against the integrator after
   it executes. The old signed support and grip budget are calculated
   from these real inputs using the stock equations; they are not a
   separate load cell or simulated mocks. Both mirrored cases must
   witness simultaneous axle contact, normal-speed travel, actual
   positive pre-transfer grip, and negative effective support.
2. One pad intentionally absent (with real opposite contact). The
   missing tyre must have zero load and grip, and its axle no transfer
   during those real samples. If the old cap or presence gating changes,
   the observer must not hide this.
3. Ordinary occupied flat accelerate then brake on a continuous physical
   road. Check actual movement, braking, four restored contacts and no
   persistent yaw drift. This is an independent narrow check with a
   dynamic body, not a comparison with BeamNG or a handling certificate.

No force or wheel data is injected into the integrator. The candidate
flag belongs to this same witness for a later separately-reviewed
runtime change; it **fails** against unmodified stock because no
post-transfer wheel force diagnostics exist there. It cannot be used
to claim an improvement at this checkpoint. The measuring subclass
adds duplicate physics queries only in bounded QA, never in game.

## Exact replay

Use official Godot 4.6.3 and the already licensed Sarband model through
its exact source and verified .import remap; no unrelated art dependency
needs to be copied. Use a temporary user Home/XDG. Output:
`user://lr070-suv-axle-support.json`. The supplied fixture defaults to
60Hz. The optional last `-- --30hz` starts a new run with 30Hz physics;
separate receipts and do not infer one cadence from the other.

~~~sh
godot --headless --audio-driver Dummy --single-threaded-scene --fixed-fps 60 \
  --path /path/to/exact-checkout --script res://qa/lr070_suv_axle_support_test.gd
~~~

Original reference for per-wheel transfer and vertical/lateral coupling:
[Bengt Jacobson, Chalmers Vehicle Dynamics Compendium](https://research.chalmers.se/en/publication/513850),
Ch. 3; and [SAE 2019-26-0068](https://saemobilus.sae.org/papers/modeling-simulation-steady-state-handling-characteristics-formula-vehicle-antiroll-bars-2019-26-0068)
on bar stiffness and lateral load transfer. Native force call semantics:
[Godot PhysicsDirectBodyState3D](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html).
No source data, design, diagrams, or exact parameters were copied.
No production merge, real-vehicle fidelity, rendered/device evidence or APK.
