# LR-102 / LR-099 · isolated offline LAN lobby v2

Owner-directed [safe handoff](https://github.com/Khayom1/orom-game/commit/d8eed3e95dd37abbb869b0a371568a380a96ec4b),
based on exact [#90 source b4b69a39](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1).
This is a source-only lobby candidate, not a playable LAN build. v2
supersedes the unaccepted v1 review cut; do not bundle v1 with v2.

## Source behavior and safety boundary

Three isolated scripts under `game/lr099/` subclass rather than replace
stock `LanSession`. The stock protocol 10 non-opt-in methods continue
to delegate. The group uses opt-in protocol **12**, stock host ID 1,
native ENet player IDs, existing local profile IDs and channels.
Group discovery will not show v1 protocol 11 as usable. The source
produces no replacement save, no phone/voice change and no live node
substitution. The stock `user://OROM-lan.json` schema is untouched.

- Hosts bind one explicit owned private IPv4 interface, three remote
  transports at most and four admitted humans including the host. Guests
  may request a room from a validated passive listing or literal private/
  link-local IPv4 and port typed manually. Discovery never auto-joins.
  No account, service, DNS, UPnP or port forwarding. Same-room disconnect
  and explicit reconnect are supported before a start vote only.
- Only the registered RPC sender can flip their readiness, bound to
  exact room and membership epoch. Membership changes reset all consent.
  Start is an explicit host intent, no pending arrivals, and every one
  of 2–4 members ready. A group precheck (`before_lobby_play`) must be
  wired and return an empty string, but it **does not authorize gameplay**.
  A missing or vetoing hook cannot start a vote. Changed party cancels it.
- The client must have an exact prior validated lobby before the next
  contiguous host prepare. Acknowledgements are accepted once and only
  from current members, bound to room, membership epoch and the prepared
  revision. The host can send a held receipt only after every member
  acknowledges. No receipt on timeout or party loss; the exact room
  closes and must be reopened. A client accepts the receipt only after
  its matching local ACK and only from authenticated host peer 1.
- Group state **never** becomes stock `hosting` or `connected`; group
  `is_host`/ `is_connected_session` are false. The source-only receipt does
  not carry world or pose, and group inbound/outbound gameplay remains
  closed, including the parent authority and broad world/actor relays.
  The group roster is transport/lobby only. This does not assert an
  ACK barrier for inherited world, player, seat, phone or audio traffic.
- Synchronous callbacks can cause Leave, route change, or opening a new
  room. Start/ACK/receipt/advertising continuations recheck the exact
  current transport, generation, local route revision, role and room
  after observable callbacks. No post-callback result is issued for the
  invalidated context. Stale room lookup closes, not auto-joins.

API choices follow official Godot 4.6 [ENet peer](https://docs.godotengine.org/en/4.6/classes/class_enetmultiplayerpeer.html),
[UDP peer](https://docs.godotengine.org/en/4.6/classes/class_packetpeerudp.html)
and [Callable RPC](https://docs.godotengine.org/en/4.6/classes/class_callable.html#class-callable-method-rpc-id).
A LAN-room discovery token is not an identity or password. Broadcast,
manual Wi-Fi/hotspot joins and permission behavior require actual lease/
native/phone testing. Exact stock pins: [baseline.lock.json](baseline.lock.json).

## Interface for the isolated UI

`group_host(name, interface_ip, port, announce)`, `group_discover(interface_ip)`,
`group_join_manual(ip, port, name)`, `group_join_discovered(listing_key, name)`,
`group_set_ready(bool)`, `group_start()`, `group_reconnect()` and `group_leave()`
are intents. A selected discovered room must pass its listing key to
retain the room binding; manual mode is for typed addresses only.
`lobby_changed(view)` and `discovery_changed(rows, scanning, reason)` are
authoritative observations, not optimistic UI.

`set_lobby_route_token(token)` is local UI correlation, never wire data.
`generation` stays constant for the whole room and route versions fence
ABA changes. `epoch` identifies the exact member cohort, `revision` its
state. `start_pending` awaits guest ACKs. `start_held` and
`lobby_start_held(view)` mean only that the source vote was unanimous;
`gameplay_permitted` is false in every group view. **Never route to the
world on either event.** The old `lobby_started` signal is intentionally
absent. The current LR‑102 ownership and the exclusive verification
lease must be reconciled against actual native source before coupling
the startup UI, scene, world authority, saves, actors or audio. This
cut does not authorize APK or runtime replacement.

## Reproduction

```sh
python3 -IB qa/test_lobby_contract.py --baseline /path/to/exact-90-source
python3 -OB qa/test_lobby_contract.py --baseline /path/to/exact-90-source
```

18 checks passed in each mode: exact blobs, executable restricted
translation of actual policy, all 30 readiness masks, real 127.0.0.1 UDP
**fixture messages** for 2–4 participants and exact vote completion,
fifth refusal, unauthorized/stale/duplicate vote refusal, member loss,
leave/replace/route-ABA guards, and static inherited-state boundaries.
No executable Python check claims native ENet/GDScript observer behavior.
The discovery test parser is a deliberately narrow fixture model.

**Godot intentionally unrun.** Prepare a new isolated loopback project:

```sh
P=$(mktemp -d /tmp/orom-lr099-native.XXXXXXXX)
python3 -IB qa/prepare_native_replay.py --baseline /path/to/exact-90-source --output "$P/fixture"
# Only after a confirmed exclusive lease and review:
XDG_DATA_HOME="$P/data" XDG_CONFIG_HOME="$P/config" XDG_CACHE_HOME="$P/cache" \
  godot --headless --path "$P/fixture" --script qa/lobby_native_replay.gd -- 28581
```

The proposed desktop replay tests actual loopback ENet parties, local
discovery/manual entry, a cancellation inside an actual signal, all ACKs,
and non-activation of world/pose. It does not test a full game scene,
Android permissions, physical Wi-Fi/hotspot, performance, audio or APK.
