# Expired guest after a long suspend

Scope: desktop Godot 4.6.3, two independently launched private loopback native
peers. No public host/phone tested. No external deployment or changes to
connection, loading, or play timeouts. The fixture blocks only the guest for
35 wall seconds after both games confirm full initial startup.

| Frozen game | Guest blocked | Further time from resume to visible reconnect menu |
| --- | ---: | ---: |
| Control: existing stock `1799702e` game code | 35.004 s | 30.770 s |
| Same source with queued-frame expiry guard | 35.003 s | 0.598 s |

Control's clock was already past its 30-second deadline on return. Queued
host poses arrived before the guest Node's next process callback; the guest
mistook them for fresh traffic and temporarily renewed that deadline while the
host had already retired the slot. No invitation or authentication failure was
observed. An earlier independent control saw the same renewal and a 20.251 s
wait; the original control was not accepted as a prompt recovery.

The guard applies only to an already-mounted, playing guest with an expired
deadline. A buffered pose or roster message cannot renew it. Normal process
teardown shows the existing reconnect screen; the player joins normally.
Both endpoints passed 36/36 on the corrected long-pause run: same logical slot,
new peer object, appropriate guest-only world remount, four personal cars, and
resynchronized civilian day. Ordinary two-cycle rejoin passed 43/43; the
deadline-boundary test passed 11/11. These results do not assert the same
timings for an Android device or carrier networking.

Private rerun: 
```sh
python3 tools/test_room_civic_local.py pause --godot /path/to/godot --logs /tmp/orom-expiry
python3 tools/test_room_civic_local.py lan-rejoin --godot /path/to/godot --logs /tmp/orom-return
godot --headless --script res://qa/room_guest_deadline.gd
```
