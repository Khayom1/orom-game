# Friends / civilian world: resumed local verification

The checks below use two independent Linux Godot 4.6.3 processes, stock district
session and menu controls, different local profiles, and private loopback.
Headless timing is **not** a phone, GPU or public Internet benchmark. No public
service, timeout/grace period, production key, or active game version changed.

| Check | What the observations establish |
| --- | --- |
| Native display retirement, 128/128 | For 32 create/remove cycles, mesh, skin, materials and overrides were retained until the retired node was actually released. |
| Ordinary guest return, host 18/18 and guest 25/25 | Two genuine leave-to-title and rejoin cycles, each with one new peer representation, original logical slot, four player cars and original host world. Does not assert foot coordinates or mobile suspend. |
| Commuter sample contract, 15/15 | At most two trips per viewer; a 17-byte single sample or 26-byte pair (application payload), bounded headroom at track endpoints, sequence rollover, old-room fallback, stale session/authority handling and teardown. |

The candidate road adapter is optional. Negotiated participants observe real
host-driven commuters on the pre-existing surveyed corridor; the guest has no
traffic collision body, driving controls or ownership for those cars. Four
personally drivable cars are a different roster. The 7.2 km corridor comes from
the transport lane, not from this network patch.

## Re-run

In a private imported checkout with the original desktop WebRTC extension:

```sh
GODOT=/path/to/Godot_v4.6.3-stable_linux.x86_64
"$GODOT" --headless --script res://qa/room_visual_retirement.gd
"$GODOT" --headless --script res://qa/room_road_wire_contract.gd
python3 tools/test_room_civic_local.py lan-rejoin --godot "$GODOT" --logs /tmp/orom-return
python3 tools/test_room_civic_local.py soak       --godot "$GODOT" --logs /tmp/orom-soak
python3 tools/test_room_civic_local.py road       --godot "$GODOT" --logs /tmp/orom-road
python3 tools/test_room_civic_local.py pause      --godot "$GODOT" --logs /tmp/orom-pause
```

Run the full pairs sequentially; they deliberately use one fixed private port.
The soak observes an unmodified clock for 790 real seconds and writes an
independent quarter-second launcher observation alongside both engine logs.
The pause test blocks **only** the guest deliberately for 35 real seconds and
requires normal expiry plus a usable menu rejoin, not uninterrupted play. Do
not treat a local success as evidence for a physical Galaxy A35 or two phones
on separate mobile networks.

## Recorded runs – 21 December 2026

- On integration `3ff069a` plus the narrow visual-lifecycle patch (public
  `6d6c19a`): the live 790-second pair passed 19/19 (10 host, 9 guest).
  Host observed 718 samples and received 5,644 player snapshots; guest observed
  723 and received 6,237. Each had zero sampled room losses, all three light
  modes, 24 occupied morning seats, an empty shift break, 24 afternoon seats
  and night. The engine observation gaps peaked at 8.318s and 7.796s; the
  independent 3,069-sample launcher observer peaked at 2.562s. This is not a
  smoothness or thermal measurement. Previous archived causes are not thereby
  established.
- On `42a0ce49` plus the same isolated lifecycle changes (`c118a716`), both
  genuine return cycles again passed 43/43 (18+25). This was the **loose,
  imported desktop stock world**, not its Android pack: the contemporaneous
  Android base was found to omit the separate field-swale script. It must not
  be reported as a successful Android run.
- On the separate transport + Friends tree (`e8d6d755` product code) the real
  distant commuter gate passed 25/25 (13+12). The host remained in its world
  5,963.7m away and advanced host-owned trip 33 by 6.97m; the guest displayed
  that identity advancing 6.00m. Ten application traffic frames were published
  and received; four invisible distant support pages; four personal cars on
  both endpoints. Neither client logged native engine errors. The first QA
  observer staging missed the finite offscreen arrival window; this was not
  accepted. The passing test stages the guest far enough ahead of a live
  scheduled trip, without changing gameplay distances, speeds or clock.
