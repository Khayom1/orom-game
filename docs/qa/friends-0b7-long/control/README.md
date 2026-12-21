# Private host/guest control measurements

These are sequential local Godot 4.6.3 ENet tests, not public Internet or handset tests. Both used the same stock 790-second fixture, transport policy, clean role profiles, separate native processes, desktop native WebRTC add-on and QA-only overlay preserving every production file in its respective Android-profile game pack.

| exact source | host | guest | zero-loss gate | maximum host / guest observation gap |
|---|---:|---:|---|---|
| 37d9b1f village school, no regional adapter | 10/10 | 8/9 | FAIL; guest missed 3 consecutive observations, then recovered | 13.749 / 11.340 s |
| 0b7b900 village school + regional adapter | 8/10 | 6/9 | FAIL; host missed 45 observations, guest missed 82, no paired night | 55.836 / 22.680 s |

The parent completed both school shifts, the empty turnover interval and night on both endpoints; the combined build completed both daytime shifts, not paired night. Both retained their unchanged strict verdicts. The combined branch failed a second full run, at a different game minute than the earlier failure in the parent directory of this report. Its specific short isolated checks passing does not clear it. Do not release this optional regional wire on this evidence. Nor is a clean strict long pass claimed for the no-wire school parent: the shorter fault recovered.

The independent launcher itself experienced 8.399 s / 20.202 s maximum polling gaps on the two runs. During the combined host’s worst framed interval, +24.475 s running its main thread and +31.007 s runnable wait were measured over 55.926 s. These scores do not distinguish overall host load, native game work, and optional wire as root cause; the earlier controls did not have per-role clock brackets, so do not treat window endpoints as exact or extrapolate to physical Android frame rate/temperature. We did not relax transport expiry or alter game time.

Both original role logs, unedited result JSONs, and external schedule traces are here. The gzip files contain only these two test processes’ counters, anonymous aggregate Linux pressure, and events from these same two logs. `launch.py` is the fixture launcher; `summarize.py` maps observed gap windows to external samples. SHA256 of *uncompressed* scheduler traces: parent `65a8ba6a73b4dffa369083d0fe6f2ea52815e515b9bf460f90036b7e7a800168`, combined `29884ad6e35a6f185dd735814d0e5ceea31b910099b5e5d3afa3177924caeadd`. QA pack SHA256 parent `5ae66c487c236d1aa3a074b8d8c835208399267ea985593414feb259a4a0e6a3`, combined `f346a486641d529d3d3fa531d9ddd062eefb0260d4368dfc9e369252cffe0b16`.
