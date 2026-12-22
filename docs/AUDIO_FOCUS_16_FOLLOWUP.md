# LEAD-AUDIO-FOCUS-01 — independent application/focus suspension

Status: **native comparison complete; isolated integration candidate**. This is a small,
isolated follow-up to source16 `1cefb799ad4b6519b02ead0aded31d546c5cdf31`.
It is not part of the delivered source16 APK and has no Android acceptance.

## Concrete defect and behavior

The original `AudioManager._notification()` treats application pause and focus
loss as the same event and either resume or focus gain as a complete release.
For example, `APP_PAUSED → FOCUS_OUT → FOCUS_IN` unpauses existing streams
without `APP_RESUMED`. Reversing the release order has the analogous defect.

The candidate keeps two independent lifecycle blockers. Each is released only
by its matching notification. Actual native playback objects are suspended
without calling `play()`, `seek()` or `stop()` on a lifecycle transition.
An output already paused by its owner keeps that prior pause intent after the
application is both resumed and focused. Duplicate notifications do not replace
the remembered intent with the lifecycle's own temporary pause.

Automatic ambient gain/restart work and occlusion sampling stop while a blocker
is active. Background transient event/voice requests are discarded rather than
replacing a paused line or creating a backlog. Foreground event selection,
pool allocation, Tajik voice routing, user bus volumes and opt-in music behavior
remain unchanged. This manager does not own the smartphone's separate player;
no phone, LAN, main, vehicle or Fauna code is changed.

Godot4.6.3's `AudioStreamPlayerInternal::set_stream_paused()` applies to existing
native playbacks and does not retain a pause flag for a player with none.
`AudioStreamPlayer3D::play()` also registers its pending stream at a later physics
tick. Therefore a notification-only flag patch would miss newly started ambient
loops and an already queued 3D source. The candidate suppresses automatic starts
while blocked and reapplies the existing pause while that pending source is
registered. It records early notifications even before setup creates players.

Primary implementation references:

- [Pinned4.6.3 AudioStreamPlayerInternal](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/audio/audio_stream_player_internal.cpp)
- [Pinned4.6.3 spatial player](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/3d/audio_stream_player_3d.cpp)

## Verification fixture and scope

`qa/audio_focus_test.gd` uses the actual AudioManager, unchanged shipped OGGs,
the real AudioServer mixer and native playback references. It injects lifecycle
notifications explicitly; it does not claim Android operating-system delivery,
physical loudspeaker behavior or subjective audio quality.

The fixture covers both overlapping release orders, duplicate events, actual
silence acknowledgement and subsequent stable silence, continuity of playback
identity/cursor, muted/gain state, user-paused and stopped opt-in music,
background requests, restored foreground effects and Tajik speech, pause before
setup, and shutdown while both blockers are active. Every observed nonempty PCM
window is saved with a hash. Pre-command queued samples are preserved separately;
the post-command response is never drained to manufacture silence.

Native pause acknowledgement requires two consecutive512-frame silent blocks
within600ms, then a separately measured160ms silent interval. Cursor stability
allows at most two mixer blocks because the public playback position is sampled
by the audio thread. Runs use actual monotonic wall time, time scale1 and a
120FPS process cap; no fixed-delta acceleration or FPS claim is made.

The same unmodified fixture can load the exact original AudioManager from the
ignored build directory. That mode is expected to expose real failures; its exit
status and raw output must be preserved, not relabeled as a successful gate.
The original file is guarded by SHA256
`e6ff1bbd0b1142dd657789610bb106412f525724806481234f39f322ec67ebf2`.

After the scheduled engine slot is released, the intended invocations are:

```sh
git show 1cefb799ad4b6519b02ead0aded31d546c5cdf31:game/audio_manager.gd > build/audio-focus-source16.gd
"$OROM_GODOT" --headless --path . --script res://qa/audio_focus_test.gd -- --audio-focus-before --audio-focus-tag before01
"$OROM_GODOT" --headless --path . --script res://qa/audio_focus_test.gd -- --audio-focus-tag candidate01
"$OROM_GODOT" --headless --path . --script res://qa/audio_context_test.gd
```

Use the official4.6.3 executable, SHA256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`,
with its hash checked before and after execution. The generated report is
`build/audio-focus-<tag>.json`; the fixture refuses to overwrite a prior report.
The required success marker for a candidate is `OROM_AUDIO_FOCUS_OK` with exit0
and a clean native log. The retained context fixture must also remain clean.

## Actual retained results

The final identical fixture ran against both implementations with no native
error or resource-leak lines. `before03` loaded the pinned original script and
exited1:12 of44 checks passed and32 failed. The candidate `candidate03` exited0:
**44/44 passed**. Some original failures are dependent continuity checks after
the first native loop was replaced; this is not a claim of32 independent bugs.
The original run also exposed ongoing automatic mix work losing ambient playback
identity during pause, in addition to the interleaved release and pre-setup gaps.

The unchanged `qa/audio_context_test.gd` passed **9/9**, exit0, on the exact same
production AudioManager hash. It retains actual shipped Tajik/bird playback,
pool continuity, separate NPC speech capture and real wall attenuation.

| Observation | Actual result |
| --- | --- |
| Engine | Official Godot4.6.3, build7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3; pinned binary hash unchanged |
| Mixer | Native AudioServer, Dummy output driver,44100Hz; no physical output-device claim |
| Final original run |18.34s in-script wall time; wrapper18.80s; failed32/44 |
| Final candidate run |10.55s in-script wall time; wrapper11.12s; passed44/44 |
| Retained context run |5.55s wrapper wall time; passed9/9 |
| Actual candidate foreground PCM |24576frames,RMS0.01915,peak0.17461 |
| Candidate observed PCM peak maximum |0.19957; no capture overflow reported |
| Observed pause acknowledgement maximum |95.676ms in this run, within the unchanged600ms bound |
| Candidate source/audio stability |Both declared source files and all9 declared shipped audio files unchanged during execution |

These runtimes are fixture durations, not FPS, mobile latency guarantees or
hardware performance measurements. No actual listening approval is inferred
from nonzero PCM.

Exact tested production SHA256:
`aabff56416e9060760490c8135fa47db65da108acb50001b4163c35c59ebc6b7`.
Exact shared final fixture SHA256:
`3a9762b83fa090d7c0e61df31ae43128426b142bb750acfe69b043758df14f5b`.

### Preserved failed attempts

- `before01` failed to parse a new fixture WeakRef declaration whose type was
  inferred from Variant. Its raw log is retained; no behavior result is claimed.
  The declaration was made explicit.
- `before02` failed32/44 and `candidate02` failed1/44. The latter correctly caught
  a capture-boundary defect in the pending-spatial case: old pre-command PCM was
  still queued, so an old silent block acknowledged the new command prematurely.
  Its160ms window contained22016frames, confirming the retained backlog. The
  corrected fixture saves that pre-command tail separately, as every other
  transition already did. It does not drain post-command data or change the
 600ms/512-frame/silence/cursor criteria. Both implementations were then rerun
  with the same final fixture, producing the `03` results above.

Raw successful/failed reports, logs and original mixed PCM are preserved in the
separate evidence archive described by `AUDIO_FOCUS_16_EVIDENCE/manifest.json`
and its save receipt. The Git candidate contains compact receipts, not duplicate
generated audio. No source assets, permissions, export settings or signing
material are changed.

[Saved raw mixer evidence](https://chatgpt.com/library?file_id=libfile_edc34ce4fe8481918fdd36885a42a6d8&account_id=bedc8365-da9d-43be-8bce-3927852174b6):
8,711,384bytes,180members, including163 original PCM windows.
Archive SHA256:
`3a873b7a88822d79f3ed11c849435d14374afa3277f933aabe12e23fd911323c`.
