# Settled-pocket handset work

This change skips transform work after the physical put-away gesture has fully
finished. It does not disable the phone service node or change the UI, media,
sound, LAN or persistence interfaces.

## Exact behavior

`Phone.sync_held_pose()` now reports whether it evaluated a pose. An opening or
reversing gesture evaluates normally. The final closing tick still writes the
pocket transform and returns `true`, so `ProductWorld` sends zero grip to the
avatar before subsequent ticks become dormant. While fully pocketed, the hidden
model and disabled lens retain their last transforms. The first opening tick
uses the player's current position and heading before any visible handset is
drawn or the hand contact is solved.

The ordinary phone `_process()` still runs its active clock, optional stopwatch,
queued save and existing service work. Music, LAN calls and messages retain
their own existing lifecycles. Both phone SubViewports were already disabled
while pocketed; this change does not claim to remove hidden viewport rendering.

## Verification contract

The dedicated full-main gate is:

```sh
godot --headless --path . --fixed-fps 60 --script res://qa/phone_idle_test.gd
```

It writes `build/phone-idle.json` and prints `OROM_PHONE_IDLE_OK` only after real
walking leaves the hidden transforms unchanged, a fresh draw retains actual
weighted-skin contact, native camera input reaches Phone Focus, final release
clears IK, an interrupted draw reverses, and the pocketed stopwatch, deferred
save and explicitly started original music still work. It also checks the
existing background/foreground behavior and native playback retirement.

Retained gates cover the related transitions: `qa/held_pose_test.gd` for all
five digits and queued finite-stone pickup, `qa/swim_objects_test.gd` for real
deep-water autopocket and touch ownership, `qa/product_test.gd` for driver and
passenger focus, and `qa/phone_audio_test.gd` for actual Music-bus mixing. They
must run on the final candidate before acceptance.

After environment recovery, the exact pinned Godot4.6.3 full-main gate passed
17 checks with a clean verbose shutdown. This is local behavior evidence; the
final source-matched Android workflow remains a separate requirement. No
frame-time reduction, measured speedup or causal explanation of the source-15
coast profile is claimed.

The lifecycle test also exposed a real existing music-resume bug. Godot reports
`playing=false` while a paused native playback is still present. The previous
toggle called `play()` in that state: the observed playback identity changed
and the song jumped from2.2027s to0.096s. The corrected toggle checks
`has_stream_playback()` and resumes the same playback; the repeated native
observation preserved its identity and advanced2.1067s to2.2027s. Background
pause and explicit foreground Play remain required. The regression observes
both the initial and current playback through weak references and requires
actual retirement before quitting, within the same bounded1s audio drain.

The before/after observations are `build/phone-pause-before.json` and
`build/phone-pause-probe.json`; the permanent regression is included in
`qa/phone_idle_test.gd`. Native AudioServer behavior is measured, not subjective
speaker quality.
