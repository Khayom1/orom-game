# LR-049 · Skip impossible seat-occupancy queries

Base: [#30, e9421b6](https://github.com/Khayom1/orom-game/pull/30). This base already includes the ridge, fauna, and navigation/finder review; there is no dependency on the in-progress household, gait, or porch-audio proposals. The three paths in this draft are isolated from those workers.

**Review draft, measurements pending.** On each existing 0.10 s context refresh, the baseline walked the whole group of resident and guest claims for each visible seat before checking whether the seat could be chosen from the observer's position. Evaluate the same geometric score before asking whether a contender is occupied. An occupied leader still falls through to the next candidate; comparison remains strictly higher-score-first with ties in original order. Actual sit refreshes and rechecks the reservation. No changes to schedule/seat state, collision, NPC count, observer or polling cadence, saves, or LAN.

`qa/seat_context_profile.gd` is the matched in-engine witness. It runs in real Main/physical Bogiston; separately labels synthetic distant seat and human-node overlays as a scaling experiment. Confirm unchanged selected context and actual named bodies/collision masks. Compare seven warmed 300-scan batches using raw elapsed microseconds and (on Linux) process CPU ticks. These are synchronous samples of the interaction scan, not whole-frame/Android FPS. Preserve the baseline fixture and use the exact same script on both sides. Use an external fake home and keep ignored `res://build/` guarded with `.gdignore`.

```sh
godot --headless --path . --audio-driver Dummy --fixed-fps 60 --script res://qa/seat_context_profile.gd
# In a disposable e9421b6 checkout, copy the identical fixture and append: -- --legacy
```

Do not promote without measured benefit at the existing real load and clean compatibility checks. No new content, CI or physical handset claims.
