# Ordinary Friends re-entry observation (QA only)

The instrumented `SceneTree` inherits the existing `qa/room_local_menu_rejoin.gd`; it does not override the stock comparison, route, input helpers, timer, pose lookup, or game code. The original gate hashes and source commit are checked directly inside each Android-resource replay ZIP prior to launch. This test uses two Godot 4.6.3 native Linux programs, private loopback ENet, distinct fresh user directories, the actual Friends screens, and the four original cars. It does not run on a phone or the public Internet.

The launcher preserves the 85-second original rejoin predicate and 390-second outer watchdog. Both joined clients must see real poses/cars and a new counterpart, the original host district and owner/slot must persist, and neither process may report a native/script/leak error. One or both clients may report secondary warnings if the fixture exits mid-load; those are retained, never converted into a successful gate.

`stock_menu_join_requested` measures the game's accepted Join button signal (the address is deliberately not recorded). The second and third guest worlds represent the two actual ordinary re-entries; the first is lobby to start, so its signal-to-mount time also includes the host's stock Start button. “Fresh pose and car” means **both counters increased after the first observation of a mounted world and real remote actor**. A positive stale count from a past session does not qualify. Polls are nominally one second: durations are observed upper bounds for events not independently signalled, not device frame times.

`phase_slices.py <run-dir>` records duration of each observed startup stage, start-to-end exterior/cell counters and sampled guest/host CPU/runqueue over the same UTC slice. The final open phase has a lower bound only. The monitor samples at nominal 250 ms. It distinguishes a game main thread that used CPU from one that was runnable but not scheduled; it does not attribute causation to a branch change or prevent system contention. Green results cannot certify every device or explain a previous failure conclusively. No microphone, credentials, saved games, public hosts, signed release, app identity or game physics is changed.

To run once all other heavy lanes have released the shared machine:
```
python run_observed.py --godot <4.6.3-exe> --project <stripped-project> --pack <exact-QA.zip> --observer <absolute-observer.gd> --expected <source-sha> --expected-pack-sha <QA-ZIP-SHA256> --out <new-proof-dir>
python phase_slices.py <new-proof-dir>
```

The passive observer's own logs are diagnostic only. Independent acceptance must continue to report the original functional assertions, source-specific PCK manifest, ordinary/live/suspend separation, native warnings and any adverse predecessor evidence. The sample timing parser has an isolated synthetic regression covering actual versus stale post-mount counters, independent of the gameplay/closure gates.
