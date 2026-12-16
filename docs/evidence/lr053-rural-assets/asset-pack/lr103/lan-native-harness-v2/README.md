# LR-103 · isolated LAN v2 native-loopback fixture source, revision 2

**Source and portable checks only; no Godot process started.** Scope is
[exact public #90](https://github.com/Khayom1/orom-game/commit/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1)
and the previously accepted [LR-102 LAN v2 source cut](https://github.com/Khayom1/orom-game/tree/8ed819de6afc63da540a7e416cab421b20fa8bd9/docs/evidence/lr053-rural-assets/asset-pack/lr102/lan-lobby-v2).
Revision 2 supersedes only the unpublished v1 fixture, not LAN v2.
The fixture changes none of those inputs, and never attaches Main,
ProductWorld, WorldCheckpoint, an assembler or a startup receiver. It is not
the older single-window QA replay copied again: native polling, exact stale
revision observation, partial-ACK ordering, route-ABA and launcher preflight
are part of this separate fixture.

## Assertions implemented, not observed in Godot

| Case | Assertions in the staged native source |
|---|---|
| Two | The actual host and one ENet client agree on the exact room, role, roster, epoch, revision and source-only held confirmation; no authority or stock world/pose/seat state after consent. |
| Three | A previously valid Ready message is sent once, late, by the same admitted peer after a third member changes the epoch. The host must observe the real message in its readiness rate record without mutating revision or readiness. Current Ready still works; the client leaves and explicitly rejoins the same room/profile while its local generation advances and old consent stays invalid. |
| Four and fifth | Four current participants receive the real roster; a fifth actually attempts an ENet connection but is never admitted, never sees a lobby, and the four members still confirm separately. |
| Partial ACK then disconnect | With the second client poll held, the host must first record the exact ACK of a different still-connected guest. The second client receives the real prepare and leaves synchronously: verify it queued no ACK and its old transport is gone before the next host poll. The host must emit the exact party-lost failure with no held confirmation or playable state. |
| Partial ACK then route ABA | One real ACK reaches the owner first. The second client's prepare observer changes its local route away and back. Before the next host poll, verify same visible token, route revision advanced exactly twice, same live transport and no ACK queued. The host must emit the explicit five-second source-vote timeout, with no held confirmation. |

The fixture uses **one Godot process**, up to five independent
`SceneMultiplayer` contexts each with its own root and actual ENet peer.
There are zero physical devices. With automated polling off, it controls
which context polls the real engine API to make the partial-ACK ordering
observable. Every network destination in the fixture is literal
`127.0.0.1`: one OS ephemeral loopback allocation per case, then the real
local ENet bind, no port scanning/retry, broadcast, discovery test, name
lookup, phone, or connectivity check. Because the engine's client socket
implementation is native, this is safe to run only in the separately
authorized private namespace with only `lo`, not on a shared device or
its ordinary app root. A failed bind or asynchronous assertion is not
a native pass. Exit 0 requires five explicitly successful case rows,
not merely five rows without an error label. In particular the real close/peer callback and true
SceneMultiplayer RPC catalog still need the engine run.

## Delegation, not another launcher

[launcher-case.json](launcher-case.json) records the fixed existing
launcher ID `lan-single-process-full-v1`, script relative path
`qa/lr103_lan_native_fixture.gd`, sole user argument `full-v1`, 65-second
inner monotonic limit and 85-second hard outer deadline. The native
launcher's single approved process, exact executable and reviewed
project bytes, attended exclusive verification lease, no-egress PID/
mount/network isolation, and fresh app user root are mandatory. None
of those is obtained by this package. There is no Godot invocation
command or independent lease enrollment in this cut.

Before loading LAN source or creating any peer, the fixture rejects
an incorrect mode, non-headless Linux context, any game main scene,
desktop logging to the app data directory, a nonmatching private app
root, missing/wrong/linked launcher marker, prior game-user entries,
or any mismatched exact source SHA. The separate launcher creates and
verifies the exact engine/project preimages, does not inherit a live
user directory, and supplies the opaque marker. The script does not
print that marker, private paths, dynamic peer IDs or profile keys;
its only game data writes would be intentionally generated fixture
profile records under that otherwise untouched private app root.
Marker equality is a refusal check, not proof of isolation or authority.

Stdout classification cannot establish native acceptance. Even a full
structured result is **untrusted** until the exact launcher's confirmed
process receipt matches this package and engine digest and records no
timeout/unexpected failures. The fixture cannot validate Wi-Fi,
Android, real devices, gameplay routing, or actual UI/phone behavior.

## Reproduce the checks that ran

Use isolated local exact #90 inputs via `--stock` and the immutable LAN
v2 package via `--lan`. The preparer checks Git blob, SHA-256 and byte
length of all four stock dependencies and three accepted LAN files.

```sh
python3 -IB prepare_fixture.py audit --stock "$EXACT_90" --lan "$LAN_V2"
python3 -IB qa/test_portable_harness.py --stock "$EXACT_90" --lan "$LAN_V2" --parser-dir "$GDPARSE"
python3 -OB qa/test_portable_harness.py --stock "$EXACT_90" --lan "$LAN_V2" --parser-dir "$GDPARSE"
```

Eight portable cases pass in each mode; they check exact staging,
source ordering and the actual native policy invocation shape, finite
reference cohort rules, and refusal of malformed, mismatched or
overclaiming transcripts. The installed standalone parser accepted
eight source files. **No engine, LAN socket, native assertion, app user
root or approved launcher run was exercised during this work.**

For handoff only, the following stages fixed files into a new private
directory; it creates **no project.godot, engine, running process,
lease or user directory**. The reviewed existing launcher owns verified
project assembly and its archive and engine pins.

```sh
P=$(mktemp -d /tmp/orom-lr103-source.XXXXXXXX)
python3 -IB prepare_fixture.py stage --stock "$EXACT_90" --lan "$LAN_V2" --output "$P/inputs"
```

API evidence:
[SceneTree explicit multiplayer polling](https://docs.godotengine.org/en/4.6/classes/class_scenetree.html#class-scenetree-property-multiplayer-poll),
[SceneMultiplayer branch root paths](https://docs.godotengine.org/en/4.6/classes/class_scenemultiplayer.html#class-scenemultiplayer-property-root-path),
[ENet bind address and maximum clients](https://docs.godotengine.org/en/4.6/classes/class_enetmultiplayerpeer.html),
[PacketPeerUDP local bind/port](https://docs.godotengine.org/en/4.6/classes/class_packetpeerudp.html),
and [desktop file logging behavior](https://docs.godotengine.org/en/4.6/classes/class_projectsettings.html#class-projectsettings-property-debug-file-logging-enable-file-logging-pc).
