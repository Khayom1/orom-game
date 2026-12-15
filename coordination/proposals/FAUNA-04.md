# FAUNA-04 — exact lead-owned adapter proposals

**Status: current scoped implementation; shared adapters proposed only.** LEAD-FAUNA-017/020 activated the separate sparse FAUNA-04 checkout after the actual FAUNA-03 freeze. Bird-owned movement/contact/senses are implemented in this branch but have not been parsed or run. The shared adapters below are NOT applied. FAUNA-03 source1ad8 and its separate native evidence remain unchanged. No public bird state, RPC, save/network version, identity, or licensed asset is changed by this proposal.

The original read-only proposal was authored against0c1e945. Every shared/source binding in its table was freshly checked against the actual04 base1ad8 below and matches exactly. Runtime bird.gd now differs by the owned implementation; its row below intentionally identifies the reviewed base, not the candidate. The lead must apply any approved shared hunk to its current combined source, not assume a later branch is byte-identical.

Inspected adapter baseline: `1ad8cc555cf1c7b226aa51678bb8af42cd612149`. All 11 source files listed below matched that exact Git blob at inspection. Eight overlap the earlier `queued04_preparation.md` / `b88a49b…` snapshot and match its hashes exactly; `lan_session.gd`, `npc.gd` and `remote_guest.gd` are additional source bindings, absent from that snapshot. The relevant mechanisms agree with that preparation note; this note narrows its adapter questions instead of repeating the anatomy/contact audit.

## 1. Authoritative horn stimulus, with its kind retained

### Current complete path

`product_world.handle_action(&"horn")` accepts the local driver (`seat == 0`), calls `vehicle.honk()` offline/on the host, or requests the existing `_request_equipment.rpc_id(1, "horn")` on a client (`product_world.gd:198–202`). The host RPC retains `_rpc_allowed(sender, "equipment", 350)` and `lan.driver_vehicle(sender)` validation before calling the same `honk()` (`744–751`). `vehicle.honk() -> void` currently only invokes `_play_effect("horn")`; that playback exits when audio is disabled or the stream/player is missing (`vehicle.gd:558–565`). There is no simulation event here and no horn serial in vehicle snapshots (`570–573`).

The existing `living_world.notify_event(at: Vector3, loudness: float, kind: StringName) -> void` clamps strength, applies radius/distance attenuation, and delivers a kind to humans but **drops kind at the bird call** (`living_world.gd:434–454`). The NPC-only normalization changes `stone_throw`/`stone_impact` to `stone`, and `threat` to `impact`; actual stone emissions also include `throw`, `place`, `splash` and `impact` (`stone.gd:76,91,114–117`).

### Minimum proposed lead edits

1. **`game/vehicle.gd`: add a simulation signal**, for example:

   ```gdscript
   signal disturbed(at: Vector3, loudness: float, kind: StringName)
   ```

   Preserve `func honk() -> void` and existing audio. Emit one `disturbed(global_position, configured_strength, &"horn")` only when `network_authority` is true, independently of whether `_play_effect` produced sound. A proposed normalized strength of `1.0` uses the current `notify_event` cap/radius of 18 m; that number is a behavior setting to approve/observe, not a measured acoustic range. Do not emit from `_update_audio`, replicated pose application, panel callbacks, or a visual frame loop.

2. **`game/product_world.gd`: connect each fleet vehicle once in the existing fleet setup loop (`70–80`).** Bind the signal directly to `game.life.notify_event`, retaining the existing horn request/driver validation. This reaches the seven birds through the existing dispatcher without a new client-to-host stimulus RPC. Direct life dispatch also avoids expanding this FAUNA-04 adapter into village/rural-person or goat behavior. If the lead deliberately chooses `game._disturbance` instead, its broader routing to all three human simulations must be reviewed as an additional shared effect (`main.gd:525–529`).

3. **`game/living_world.gd`: pass original `kind` as a fifth bird argument at line 454**, leaving the NPC normalization/attenuation unchanged. In `_on_alarm_flight` (`485–491`), pass `&"flock"` as the fifth argument and retain `from_flock = true`, its seven-metre neighbor limit, and its attenuation. The fourth boolean is still the one-hop rebroadcast guard; a textual kind must not replace it.

The implemented **FAUNA-owned bird API** is backward compatible:

```gdscript
func hear_event(at: Vector3, strength: float, clock: float,
        from_flock: bool = false, kind: StringName = &"generic") -> void
```

Existing three-/four-argument calls, including `qa/shared_objects_peer.gd:122`, remain valid. Retain strongest-pending-event coalescing and individuality. Store pending kind with the winning event only; otherwise a weaker later footstep can relabel a pending horn. Avoid a new always-flee rule or synchronized flock takeoff solely because a kind is available.

**Boundary/risk:** routing a new horn to `life.notify_event` also records a `horn` observation in its human listeners. Their current `npc.hear_event` records all kinds and advances its decision timer, but only enumerated impact/footstep/water kinds alter alarm/relationship/interest (`npc.gd:198–214`). Preserve those lists; do not silently map a horn to `impact`, which would also change human relationship behavior. This adapter proves a simulation stimulus path, not remotely audible horn playback; the present vehicle packet contains no horn event.

## 2. Remote-player perception through accepted host state

### Current gap

`bird._perceive_player(clock: float) -> void` reads only `ecosystem.player` (`bird.gd:154–165`). Authoritative host birds therefore do not inspect the other three possible players through that function. Replicas have bird `_process` disabled, so enabling their AI would create competing decisions rather than repair the host's observer set.

The host already owns useful accepted data: `lan._player_data` checks finite position/velocity/yaw, world bounds and pose vocabulary; `_accept_player` rejects old sequence values and adds a **host-local** `host_tick` (`lan_session.gd:417–449`). `shared_objects._actor_state(peer_id: int) -> Dictionary` already rejects remote states older than its existing 3000 ms limit (`151–156`). `MAX_PLAYERS` is four. The product's interpolated avatar nodes are presentation proxies (`product_world.gd:529–590`), and can continue moving toward a stale target; their existence alone is not fresh authority evidence.

### Minimum proposed lead interface

**`living_world.gd`:** add an optional provider and one read method, retaining its existing `player` property for compatibility:

```gdscript
var bird_observer_provider := Callable()
func bird_authority_observers() -> Array[Dictionary]
```

The return rows are an internal interface, **not new wire fields**: `{peer_id: int, position: Vector3, velocity: Vector3, pose: String}`. With no provider, return only the finite local player row; this keeps standalone living-world fixtures working. Do not include display name/profile/private fields or reuse the optional map-location-sharing UI as a prerequisite for normal in-world perception.

**`shared_objects.gd`:** add `func bird_authority_observers() -> Array[Dictionary]`, bind it during `setup()` after game/product/LAN references exist, and return at most four rows. Include the local player; on the host only, include known nonlocal peers whose `_actor_state()` is fresh, finite and accepted. Read their accepted `state.position`/`state.velocity`/`state.pose`, not a raw incoming RPC dictionary or an indefinitely retained `remote_guests` transform. Use the existing freshness and seat/pose context; do not relax `_actor_state`, pickup gates or player validation. A connected replica should not present remote observers as simulation authority.

The implemented bird controller consumes this optional bounded list at its existing staggered decision cadence, select the closest relevant threat before a capped LOS query, and retain courage-based response. A maximum of four observer rows does not justify four new rays per bird every frame. Vehicle proximity can use the current authoritative `orom_vehicle` group and `movement_speed()` API; it does not require modifications to vehicle forces or driver ownership.

**Authority/LOD distinction:** authoritative flight/ground support must remain active near a remote observer even when the host's local player is far. The observer union is suitable for deciding whether simulation/contact work is needed. The replica's displayed pose and audio listener remain local to that peer. Do not replace local listening with the host/remote minimum distance, or make bird decisions conditional on a local camera being nearby. No timing or cost improvement is claimed by this source proposal.

## 3. Explicit role handoff plus continuous replica pose time

### Preserved public contract

Keep these exact six states: **`forage`, `drink`, `rest`, `alert`, `fly`, `perch`**. `shared_objects.receive_state` rejects every other state (`395–400`). Preserve `bird._animate(delta: float, clock: float) -> void`; `_tick_birds()` invokes it directly on replicas after assigning the existing position, rotation, heading, state, age and flight fields (`443–458`). Launch/cruise/glide/flare/contact substates must be internal and derivable from these existing fields if they are needed on both peers. Do not use unsent host RNG decisions or timers as required inputs for a replica phase.

### Required handoff adapter

`product_world._session_changed()` disables `life._process` on clients (`684–697`); `shared_objects.role_changed()` only toggles each bird's `_process` (`335–351`). This does **not** prevent external `hear_event()` calls: for example, the client's ordinary `main._step()` still invokes `life.notify_event()` (`514–522`). A disabled bird can therefore accumulate a local pending alarm which is evaluated when offline processing resumes. This is a direct code-path risk, not a newly executed reproduction.

The FAUNA-owned method `func set_simulation_authority(enabled: bool) -> void` now exists. It sets processing and clears private state on every explicit boundary, including a repeated role. Call it from lead-owned `shared_objects.role_changed(is_replica: bool)` alongside the compatible existing `bird.set_process(not replica)`. The implemented method rejects new local AI stimuli while disabled, clears pending local alarm/contact/flight-planning caches at the role boundary, and rebuilds safe transient movement intent from the current received pose when authority returns. Ground goals rebase to the received root; a measured small crouch during received takeoff is restored before authoritative flight. Replica near-zero-progress flight may infer a supported crouch for pose only; exact host peck/wing phase still needs combined native observation. Preserve the seven nodes/IDs and their public states. Keep `_animate()` available while authority is false; it must not choose goals, advance needs/fear, emit alarm/call decisions, or move the authoritative root.

Clear each `_bird_targets[index]` and any new private pose-sample-age cache on a session change. Present code clears stone targets but leaves bird targets (`340–349`), so a newly connected session can temporarily animate old-session bird rows before its first accepted baseline. A role boundary should also invalidate any new foot/perch contact cache without teleporting the bird. Moving bird AI into an independently running `_physics_process` would require explicit corresponding role/pause gating; keeping the current `_process` ownership avoids that extra shared change.

Clock caveat: replica animation receives `_bird_clock` from host object snapshots, whereas resumed offline `_process` reads `life.clock_seconds`, which was not advancing on the client. Rebase/clear bird-local presentation phases at authority handoff; do not change the shared human/world clock to hide a bird phase discontinuity.

### Small lead-owned presentation-time correction

Currently `_tick_birds` assigns `bird.state_age = row.age + delta` afresh on every physics tick, and reassigns `flight_elapsed` to the unchanged row value. Between world samples, age therefore does not accumulate and flight elapsed remains at the sampled value. The packet interval is 90 ms (`lan_session.gd:31`). Existing clock-driven wings conceal part of this, but a new glide/flare/landing phase derived from `flight_elapsed` would visibly step.

Add a private per-bird **time since the accepted sample**, initialized during setup, reset only when a valid row arrives, advanced by `delta` only in the existing connected/unpaused replica tick, and cleared on session change. Use `row.age + sample_age` for presentation age, and `min(row.flight_elapsed + sample_age, row.flight_duration)` for the visual phase while the received state remains `fly`. This creates no new network field or client arrival decision. Keep root translation under existing snapshot interpolation, keep the received state until a new host row changes it, and never call `_fly()` or emit touchdown/alarms/calls from this visual advancement.

Before storing an accepted bird row, check any fields used by the new pose math: finite heading/age, nonnegative age, finite endpoints, positive finite flight duration, finite nonnegative elapsed/height, and allowed landing state. Present code checks finite root position/rotation and the six-state whitelist, but heading/age are converted without a finite test; duration may be zero and `landing` is unrestricted (`395–403`, `451–457`). Retain the last valid sample on rejection. The original peer/state/packet security gates remain intact.

An adjacent presentation-only issue is `bird.rotation.lerp(row.rotation, ...)` (`450`): linear Euler-yaw interpolation across ±PI takes the long turn. If the lead accepts this narrow correction, use angle-aware yaw interpolation while preserving existing root interpolation and authority; it is independent of phase extrapolation and should be assessed separately.

## 4. Explicit remote-audio boundary

`life.bird_call(at, variant)` first gates on the host-local player's distance <28 m (`481–483`); main then calls `soundscape.event(&"bird", at, 0.48, variant)` (`main.gd:178`). Bird snapshots contain no call event, and replicas do not run call decisions. Consequently the observer adapter alone cannot make a host-selected call audible to a remote player near the bird while the host is far.

If remote call audibility is included in FAUNA-04 acceptance, the lead must separately grant a bounded host-call event adapter: host-selected bird ID/variant, finite position, deduplication, existing call cadence, and playback through each peer's existing local soundscape distance/pool/masking/occlusion rules. It must capture the host-selected event **before** the current host-local 28 m filter. No arbitrary paths or audio payloads are needed. Do not reuse speech RPCs by widening their path allowlists, turn on replica AI, or add snapshot/RPC fields under the guise of a pose-only change. This note requests a protocol decision rather than treating new transport as already authorized. Remote horn audio has the same separate event-transport limitation.

## Acceptance deltas to request after allocation

Existing `qa/shared_objects_peer.gd` already observes an actual host alarm flight, client flight state/root proximity, and restored offline processing (`122–125`, `203–205`, `212–214`). Retain it unchanged. It does not establish horn delivery, kind retention, remote-player perception, continuously changing replica phase, or absence of a queued client-local alarm after disconnect.

The narrow additional evidence should cover: an accepted remote driver's real horn versus rejected non-driver request; identical bird response when vehicle audio is disabled; kind retained through strongest-event coalescing and the one-hop flock path; host far/remote player near with one host-owned decision; replica pose advancing between two ordinary snapshots without root/goal/call authority; stale-player exclusion; reconnect before first baseline; and disconnect without replaying a client-only alarm. These are proposed checks, not executed tests or reasons to weaken current gates.

## Exact inspected source bindings

All paths below identify the reviewed base tree. All eleven hashes were independently rechecked against `1ad8cc555cf1c7b226aa51678bb8af42cd612149` when this current proposal was written. The candidate bird.gd is different; protected shared files remain byte-identical.

| Source | SHA-256 |
| --- | --- |
| `game/bird.gd` | `8bd79d38f767e0760357de83ba9f15a76fc0e424014027e89dd15e828bd4e88b` |
| `game/living_world.gd` | `b87034384ffcc3ee8047a8a82bd87cbbdf52fcc32e27c62367ba772ccdeeb89b` |
| `game/vehicle.gd` | `e9eb30dce1c256e71dedc75c0d74aaab3f4da9e27c9f9c8433a785871b73f0d2` |
| `game/shared_objects.gd` | `4e200aded8d239382858bd2fe8bf74499310d776353786bd450174bcddc6dd9b` |
| `game/product_world.gd` | `94fa114a21fc76a605ca1eda67460ccc178fa936055d94ef3b955f673b1bd23f` |
| `game/lan_session.gd` | `acdc80e81e65ab1c29f8165fd4f6d51b57650984b707b241a540a5c8b522a0d1` |
| `game/main.gd` | `e05d64d9900bbfa122bc468039fa1d791da004b2feb307cf575e1183ae4a9cac` |
| `game/npc.gd` | `90a4cc59fe8c538b48403eb547840f4cde955790a8e6dbeb9700df61f6d07975` |
| `game/stone.gd` | `0eb478101637c5c49990007ebb513a81513fe0599dd1f9dd8a9cc3bb536b7db4` |
| `game/remote_guest.gd` | `0231ac15f06589d22ded82675a771bd48eb59571d34e8c7ea0b037df62f116e6` |
| `qa/shared_objects_peer.gd` | `193f4add49fe2417e5c45ae68f829bc75b7386f59bf442aaa68d35dcb19091de` |

## Current implementation interfaces and limits

`Bird._perceive_player` calls optional `ecosystem.bird_authority_observers()` and separately supplies the fresh local player. The senses helper accepts at most four total observers and deduplicates the local peer ID; only `peer_id`, finite `position` and finite `velocity` are required. A provider may include the local row, which is deduplicated. The provider is responsible for accepted host freshness; the helper does not read raw LAN state or avatar proxies. It chooses one strongest candidate and makes at most one LOS ray per staggered sample. Its return is diagnostics, because the event is already queued internally.

The existing wire does carry `landing`, restored into `_landing_state`. Authority rebase preserves that allowed value. The final target behind an intermediate avoidance waypoint is private: a resumed perch derives its known lodge marker, a drink derives a fresh real bank proposal, and an elevated rest/forage endpoint derives a ground proposal beneath it. All such proposals still require the ordinary body sweep and actual landing contact. This is controlled transient reconstruction, not a new wire field or proof that the original peer gate passed.

The current source provides a local disabled-process guard in `hear_event` and a pose-only `_animate` guard, in addition to the explicit authority API. These guards do not replace clearing the shared old-session bird target table or advancing presentation sample age correctly. The original shared-object peer test remains unchanged and pending for this new source; its120-second workflow outer/110-second peer inner limit and0.8-second host stagger are not shortened.

At base1ad8 and this candidate, the sole perch provider remains `living_world.bird_perch_point`: lodge porch rails or the existing ground fallback. No revised bird consumes Terrain04's rural tree mesh/crown/branch/orchard anchors. The new sweep observes actual existing collision objects; a changed rendered crown is not silently treated as a new physical perch. Native supported-lodge acceptance remains Fauna's responsibility.
