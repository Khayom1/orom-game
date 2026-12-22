# West village head-on traffic: independent replay

Actual Solo entry through the stock touch Title, Godot 4.6.3 Linux headless
(“Android-safe” game profile). This is a native simulation test, **not**
performance, renderer, signed APK, Galaxy A35 or Friends verification.

The north-up minimap’s two road lines identify the photographed bend at
about (-422.76, 209.25) in **game-world** x/z. This is the SW leg of
`west:377212651`, near (-413.87, 202.78), not the morning natural jam ~77 m
away on the same road. In `qa/world_traffic/west_exact_fork.gd`, the two
original actor classes start just over seven metres apart on their **native**
mapped track poses at 21:45, with one existing private Opel optionally
parked on the other side. There are no fixture position edits to either
driver after initialization. The observed player is not used as an
obstacle in that fixture. The tested release solver matches `fee198f`
SHA-256 46a7465fcccf1b040aa54d6696dd2993a9d4b41ba85701fe0d4fd3090713ed84.

| Photo test (43 s) | Both stopped | Reverse | Pullout completed | Physically supported pullout frames | Overlap / body loss / parked drift |
| --- | ---: | ---: | ---: | ---: | --- |
| Prior density build, clear shoulder | 2,464 frames | 0 m | 0 | n/a | 0 / 0 / 0 m |
| Exact tagged shoulder | 334 frames | 8.031 m | 1 | 786/786 | 0 / 0 / 0 m |
| Same tagged shoulder with physically blocking fixture posts outside travel lane | 2,507 frames | 0 m | 0 | n/a | 0 / 0 / 0 m |

In the clear case, the sedan waited in the bay 118 native ticks; the same
West taxi physically passed. The sedan continued +90.73 m and the taxi
+209.19 m. Peak continuous frame step across both bodies was 0.113 m.
No test posts, altered stations, or fixtures are included in gameplay.
If safe room is unavailable, continued stopping is expected, not ghosting.

`west_native_encounter.gd` also exercises entirely normal public scheduled
admission on hours 07:53 and 19:22, changing only the game clock and the
observer’s initial selection. v9c (same solver family, before adding the
photo tag) dropped stationary wait from 1,870 to 323 morning ticks and
1,837 to 348 dusk ticks; both completed with 0 overlaps/unsupported frames
and unchanged IDs in the sample windows. An earlier v8 safety run moved
a real player with stock touch onto the chosen morning shoulder. With the
player there for 542 ticks, traffic held; it passed only as the walker
left, 0 inset capsule contact samples. The matching morning v8 test
also retains a nearby original parked Opel, unchanged.

To run using the project’s native QA resource pack:
`--headless --fixed-fps 60 --script res://qa/world_traffic/west_exact_fork.gd -- --android-safe-profile --parked`
(add `--expect-stock` only on the old baseline; add `--closed-bay` only
to test actual obstruction). The natural paired test uses
`west_native_encounter.gd -- --android-safe-profile --minute=473 --side=34 --rotate=.42 --id=1000010 --frames=2160 --expect-fixed`
(or `--minute=1162 --id=1010013` for dusk; `--expect-old` on the baseline).
The pedestrian proof uses `--pedestrian` in place of `--expect-fixed`;
the phase transition timestamps can be inspected with `--trace`.
