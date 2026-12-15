# FAUNA-04 — bird perception and ordinary calls

## Status and scope

`game/fauna_quality_bird_senses.gd` is the FAUNA-owned, private decision helper
used by `game/bird.gd`. It selects and dates disturbances, proposes a bounded
in-flight response, and chooses an ordinary bird recording when the owning
controller reports suitable contact and context. The owning bird continues to
apply movement, fear, courage thresholds, contact validation and public state.
The six public states remain `forage`, `drink`, `rest`, `alert`, `fly`, `perch`.

This is a source implementation checkpoint. No FAUNA-04 Godot parse, native
fixture, mixer capture, gameplay recording, physical-device measurement or
listening review has been run for this helper. No FAUNA04 native allocation
has been consumed. There is no installed standalone
GDScript parser in this workspace. The source review and compressed-file hash
comparisons below must not be described as native acceptance.

The helper is a `RefCounted` object with a weak reference to its owning bird. It
creates no audio player, stream, bus, network message or save field. Its pending
event, last delivery and last perception are each one bounded dictionary. A
private queue holds at most eight candidate identity strings, with no retained
positions, velocities, targets or visibility results.
Diagnostic counters are cumulative scalar values. It retains no remote-player
row, vehicle node or temporary ray-hit collider after a perception call.

## Integration contract

```gdscript
setup(owner: Node3D, bird_id: int, clock: float) -> void
set_authority(enabled: bool, clock: float) -> void
hear_event(at: Vector3, strength: float, clock: float,
    from_flock: bool = false, kind: StringName = &"generic") -> void
perceive(clock: float, courage: float, local_player: Node3D,
    vehicles: Array = [], accepted_observers: Array = []) -> Dictionary
consume_due(clock: float, state: String) -> Dictionary
call_variant(clock: float, context: Dictionary) -> int
debug_snapshot() -> Dictionary
```

The bird calls `setup` after its ID and ecosystem clock are available. An
authority boundary calls `set_authority`, which discards the pending event and
private timing, resets the call delay to 3–12 simulation seconds, and clears the
last perception/delivery and fair identity queue. A backward authoritative clock also rebases private
state. This does not change the living-world clock or a received bird pose.

**`perceive` queues internally.** It chooses at most one candidate, performs at
most one visibility query, and sends that visible winner through its own
`hear_event` once. Its returned dictionary is diagnostic; the owning bird must
not enqueue it again. `consume_due` retrieves and clears the one due event on a
following frame. It returns `{}` when no event is ready. The existing
three-/four-argument public `bird.hear_event` calls remain valid; `kind` is an
optional fifth argument.

| Delivered field | Meaning |
| --- | --- |
| `position`, `strength`, `kind`, `from_flock` | The complete winning disturbance, retained together. |
| `issued_at`, `due_at`, `expires_at` | Simulation-clock issue, response and expiry times. |
| `distance_m` | Source distance measured again at delivery. |
| `near_hazard`, `in_flight` | Delivery context, without changing movement. |
| `redirect_recommended`, `redirect_after` | Advisory in-flight redirection decision and its next ordinary eligibility time. |

`debug_snapshot` exposes the one pending event, last delivery/perception,
accepted/coalesced/rejected/expired/delivered counters, perception and ray
counts, call selections/blocks, and next call time. Perception diagnostics
explicitly distinguish fresh local, accepted-provider-only, combined and absent
observer sources. They do not establish that a network adapter exists.

All decisions require a live owner inside the tree, processing enabled, helper
authority enabled and an unpaused tree. A fixture using a plain `Node3D` must
enable its processing explicitly; the production bird already has `_process`.
Disabled replicas receive no new local decision through this helper. Complete
session-transition hygiene still requires the lead-owned role adapter to call
the bird's authority method; a process flag alone does not report a missed
disable/re-enable transition.

## Dated disturbances and flight response

The existing living-world dispatcher already attenuates incoming bird strength
by distance. `hear_event` therefore clamps a finite strength to 0–1 but applies
no second attenuation. It retains the original response delay exactly:

```text
random(0.09, 0.40) + actual source distance in metres * 0.025 seconds
```

Strength below 0.05 and invalid input are rejected. Only a strictly stronger
event replaces a pending one. An equal or weaker later footstep cannot change
the winning horn's position, kind, flock flag or deadline. The winning event
expires after three simulation seconds; arrivals already more than three
seconds behind the helper clock are rejected. There is no unbounded event
queue or catch-up replay.

Due events are delivered while `state == "fly"`. A direct non-flock event of
strength at least 0.35 is a near-hazard candidate within 4 m, or within 6 m for
vehicle/collision kinds. An ordinary redirection recommendation has a 0.75 s
cooldown; a direct source within 1.25 m can override that cooldown. Other due
events still reach the controller without a redirection recommendation. The
controller must retain its courage threshold and validate any new path; these
helper settings are behavior heuristics, not a collision-safety guarantee.

Legacy calls use `generic`. `from_flock = true` changes a default generic label
to `flock` and always excludes the event from direct-hazard redirection. The
fourth boolean remains the existing one-hop flock propagation guard. Giving
an event a kind never creates another alarm sound or a new public bird state.

## Bounded fresh perception

The helper samples no more often than every 0.30 simulation seconds. The
owning bird may call it at its existing staggered, slower decision cadence.
At most four observer rows are considered, including the known local player,
and at most the first four supplied vehicle nodes are examined. There is at
most one ray per sample, using the existing world/vehicle layers `1 | 16`.
An identity-only queue starts in strength order with deterministic identity
ties. Each sample removes absent identities, appends new identities behind
those already waiting, and rotates the selected front identity to the back.
The selected geometry always comes from the current validated input. A
continuously eligible candidate receives a ray within at most eight eligible
opportunities even if inputs are reordered, another identity churns, or the
strongest candidate is repeatedly behind a wall. This is an opportunity bound,
not an unconditional wall-time deadline; the owning Bird's cadence and pauses
still apply. The target vehicle's own collider or a descendant collider is
accepted as a visible target. No weaker fallback receives an extra ray in the
same sample. Duplicate vehicle references consume one candidate identity each.

This corrects the concrete starvation defect identified by LEAD-FAUNA-024 in
published4b122a2. The additive fixture uses a real wall with a stronger blocked
target and weaker visible target, then moves, restores and removes the wall.
It also tests all eight candidates, fresh position/velocity use, input-order
changes, identity churn and authority/clock resets. Native hazard boxes in that
fixture are disclosed measured-velocity contract fixtures, not a full SUV or
LAN simulation. These additions remain unparsed and unrun.

These limits are source-level work bounds, not measured speed improvements.
The helper issues no support/landing rays; those belong to the bird contact
controller. Its maximum perception-ray rate is one per 0.30 s per active bird,
with no catch-up loop after a slow frame.

The local player is read from the actual supplied node on each sample. If it
is the existing `CharacterBody3D`, its current `velocity` is recorded in the
diagnostic; a plain-node fixture has explicitly zero velocity. Position and
velocity must be finite. Player perception preserves the original radius
`1.9 + (1 - courage) * 1.35` and strength
`clamp(1 - distance / (radius + 1), 0, 1)`.

Accepted remote rows must have an integer positive `peer_id`, finite `Vector3`
`position` and finite `Vector3` `velocity`. Duplicate and local IDs are skipped.
The caller must obtain these rows freshly from the lead-approved host adapter,
whose existing host-local age and packet acceptance gates remain authoritative.
The helper never reads LAN dictionaries, raw RPC payloads or interpolated
avatar transforms, and it does not cache rows. With no provider it uses the
fresh local player only. Missing/invalid local input is recorded explicitly.

Vehicle motion comes from the existing `orom_vehicle` group and actual
`RigidBody3D` nodes. Both the SUV and derived pickup expose
`movement_speed()` and `network_authority`; the former otherwise returns a
replica presentation velocity, so authority-false and frozen bodies are
excluded. A candidate must have finite actual `linear_velocity`, planar speed
above 0.20 m/s and `movement_speed()` above 0.20 m/s. The helper never infers
motion from the presence of a vehicle or a driver.

The vehicle attention radius is `clamp(3 + min(speed, 22) * 0.55, 3, 14)` m.
A bounded 0.55 s closest-approach projection of actual planar velocity ranks
nearby candidates. The current source position is retained for the original
event delay; projection does not teleport a source or mutate vehicle physics.
This is anticipatory perception, not a predicted collision proof or a measured
sound-pressure model. A stationary horn still needs the separately proposed
authoritative horn-dispatch adapter.

## Contextual ordinary calls and existing mixer controls

`call_variant` receives `hour`, `wind`, `rain`, `storm`, `quiet`, `fear`, `state`,
`contact` and `audio_allowed`. For a visible bird, `contact` comes from its
current evaluated skin/stance result, rather than merely the activity name.
The original `visuals_enabled = false` simulation fixtures intentionally allow
a logical call when actual support probes report `mode = logical`, `supported`
and `footprint_ready`. This compatibility path keeps `calibrated` and
`contact_valid` false; it permits no skin-contact proof or food/water
consumption. A missing model while visuals are enabled does not qualify.
`audio_allowed` is permission for a logical call under the current active/tree
and authority context. It must not be derived from `Soundscape.enabled` or a
muted Nature bus: the original `qa/residents_test.gd` observes logical
`bird_called` signals during inspection while physical sound playback is off.

A call requires finite weather/hour/fear values, the contact permission above,
no storm or quiet state, hour in `[5.5, 19.6)`, wind at most 0.73, rain at most 0.018, fear
below 0.25, and state `forage`, `rest` or `drink`. A blocked check schedules one
new check after 1–2.5 s; it produces no overdue burst. A permitted call keeps
the original 6–16 s interval and morning multiplier 0.65, with an additional
weather multiplier `1 + wind * 0.45 + rain * 12` using the allowed clamped
weather range. This yields a minimum 3.9 s ordinary interval. The three indexes
are varied without selecting the immediately preceding clip again.

The helper returns `-1` or an index 0–2. The owning bird routes a selected
index through the existing `living_world.bird_call` signal. The current main
connection uses `soundscape.event(&"bird", at, 0.48, variant)`. Existing
Soundscape code retains Nature routing, user gain/mute, positional attenuation,
0.94–1.06 pitch variation, cached streams, twelve effects slots and the two
reserved interaction slots. A new masked call may be dropped rather than
cutting an active tail. The helper creates no second voice pool and changes no
bus or volume setting.

Physical pause/focus handling and stream retirement remain owned by the
existing audio manager. This helper blocks tree-paused decisions and accepts
the caller's active permission; it does not implement application notification
ordering or claim the shared manager's interleaved-focus issue is repaired.
Those lifecycle gates require the lead's actual shared-audio change and native
mixer evidence. The helper itself has no playback object to retire.

The current `living_world.bird_call` filters on the host-local player's 28 m
distance and existing bird snapshots contain no call event. Accepted remote
observer support alone does not provide remote audio. A remote call transport,
stationary horn routing, fifth-kind forwarding and explicit shared role
callback remain lead-owned adapter work, as described in the queued FAUNA-04
adapter proposal. This implementation adds no RPC or wire/save field.

## Existing recording provenance and byte verification

The current repository manifest and `NATURE-RECORDING-LICENSES.txt` attribute
the three clips to **House Sparrow**, by **Gypsypkd**, recorded in India on
5 September 2010 and dedicated to the public domain by the copyright holder.
The source is identified by the
[frozen Wikimedia description revision](https://commons.wikimedia.org/w/index.php?title=File:House_Sparrow.ogg&oldid=1255378894)
and its [licensing declaration](https://commons.wikimedia.org/wiki/File:House_Sparrow.ogg#Licensing).
This is the existing project attribution; no new recording acquisition or
independent biological classification was performed for FAUNA-04.

The manifest identifies the original source SHA-256 as
`74be92d234318a9d164b5a07b93e5a6a70220484b02684b776c94288ff73ab50`.
Its three outputs are documented as 2.35 s mono excerpts starting at 1.1 s,
5.1 s and 10.0 s, with 1.5 kHz high-pass/9.5 kHz low-pass filtering, 60 ms edge
fades, gain adjustment and Vorbis encoding. They are ordinary sparrow calls;
neither the manifest nor this work labels them specific alarm recordings or
recordings made in Tajikistan.

| Existing output | Compressed bytes | SHA-256, matching the manifest |
| --- | ---: | --- |
| `assets/audio/bird_recorded.ogg` | 24,912 | `7018ec02b1e8e653e3938a4139be034b4f4bc4b734b94a19413e14b99f6a77b2` |
| `assets/audio/bird_recorded_1.ogg` | 24,954 | `90992ee607f5b9e5314636343a69dc7bd59fb9402628b6bf39311a220693eb22` |
| `assets/audio/bird_recorded_2.ogg` | 24,672 | `895b64b1735360f79929fe221fc0acdc5f7d7bf6a5c1fb267f1f22e61105d3fa` |

Total compressed payload is **74,538 bytes**, with no new audio asset. For this
source checkpoint, the manifest/license bytes were read through `git show`
from FAUNA-04 base `1ad8cc555cf1c7b226aa51678bb8af42cd612149`. Actual compressed
clip bytes were read, without decoding, from the preserved FAUNA-03 checkout
at `/tmp/orom-fauna-recovery-40da3e340e53/orom-fauna/assets/audio`. Every hash
matched the FAUNA-04 manifest. The sparse FAUNA-04 checkout intentionally omits
audio assets; none were restored or copied. These hashes establish byte
identity, not current decoder/mixer success or subjective sound quality.

| Read-only source binding | SHA-256 |
| --- | --- |
| `assets/audio/sources.json` | `cb144d623193f4312f9933cb860a64bf1a2b3abbb27a02efca2ea4606ac2979b` |
| `assets/audio/NATURE-RECORDING-LICENSES.txt` | `9114ecf0e1f1e421eb4babc5e61bd4ca4926824f834d3d9fa611f0f21daec879` |
| `game/audio_manager.gd` | `e6ff1bbd0b1142dd657789610bb106412f525724806481234f39f322ec67ebf2` |
| `game/living_world.gd` | `b87034384ffcc3ee8047a8a82bd87cbbdf52fcc32e27c62367ba772ccdeeb89b` |
| `game/vehicle.gd` | `e9eb30dce1c256e71dedc75c0d74aaab3f4da9e27c9f9c8433a785871b73f0d2` |
| `qa/residents_test.gd` | `8121eb92e2cd6679292393f92a05527f1c6a35199ce84200ff75e0ff49bfa3a7` |

## Required later evidence

After a fresh lead-granted native slot, the actual integrated bird should
establish strongest-event/kind retention, unchanged response delay and courage
gates, expiry and authority clearing, visible moving-vehicle perception versus
parked/replica exclusion, and a meaningful nearby event during flight. The
original resident gate must retain morning calls and rain/night quiet behavior.
Tests of remote freshness, horn routing or role handoff must exercise the real
accepted shared adapter when it exists, not fabricate a local helper row and
claim network acceptance.

Any audio claim beyond byte identity needs actual playback and mixer evidence
through the existing Nature route, with user volume/mute, pause/focus and
whole-world retirement observed on the final source. A logical call counter
alone is not a PCM sample or listening review. Pleasantness, natural mixing,
device speaker quality and measured performance remain unestablished here.

## Primary engine references

- [Godot 4.6 static typing](https://docs.godotengine.org/en/4.6/tutorials/scripting/gdscript/static_typing.html): explicit types and object casts used at the helper boundary.
- [RigidBody3D](https://docs.godotengine.org/en/4.6/classes/class_rigidbody3d.html): actual `linear_velocity` and `freeze` properties; this helper reads them without applying forces or changing transforms.
- [PhysicsRayQueryParameters3D](https://docs.godotengine.org/en/4.6/classes/class_physicsrayqueryparameters3d.html): world-space endpoints, collision mask and RID exclusion for the bounded visibility query.
