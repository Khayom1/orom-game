# LEAD-VEHICLE-AUDIO-02 — vehicle audio during application lifecycle

This isolated candidate starts at cabin source
`1e3b1023b77fc992de4cd021fcb675e43cb6f03d`. Its boundary is the audio and application
lifecycle functions in `game/vehicle.gd`. The pickup inherits these functions;
its own model, sound files, physical force model and runtime remain unchanged.

## Concrete production path

The three native spatial players for engine, tyres and transient horn/panel sounds
belong to each vehicle. They are outside `AudioManager`'s player collections.
The existing vehicle application notification only resets acceleration, steering
and brake input. Its physics callback independently calls `_update_audio()`, which
starts an eligible engine or tyre stream whenever `playing` is false. Therefore
fixing the soundscape manager alone cannot suppress vehicle audio, and merely
setting `stream_paused` can trigger a restart on the next physics tick.

The intended correction keeps application pause and focus as independent blockers,
prevents background transient requests, preserves an active native playback while
blocked, and checks the current engine/rolling/audio-enabled state before release.
Existing controls and vehicle simulation continue through their original paths.
User bus gains and mutes remain independent. Exiting the scene must retire paused
native players without retaining their decoder resources.

The pinned engine source explains the pending-play boundary:
[AudioStreamPlayer3D](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/3d/audio_stream_player_3d.cpp)
registers a requested stream in its internal physics notification, and
[AudioStreamPlayerInternal](https://github.com/godotengine/godot/blob/4.6.3-stable/scene/audio/audio_stream_player_internal.cpp)
tracks native playbacks independently of `playing`. Its pause setter cannot
retain pause state before AudioServer registration. The test measures this
boundary with real PCM and keeps the response tail instead of discarding it.

## Actual validation contract

`qa/vehicle_audio_focus_test.gd` instantiates the complete SUV and pickup separately
on a flat physical fixture. The existing isolated `allow_unoccupied_input` test
flag permits real acceleration, braking and tyre contact. No substitute PCM,
microphone, forced speed, disabled collision, fixed FPS or accelerated clock is
used. The listener is attached near the actual vehicle audio sources.

The gate records the real AudioServer output as WAV files. Every notification's
queued pre-command samples and subsequent response are preserved. Two quiet
512-frame blocks acknowledge silence within 600 ms; a separate stable window
must remain quiet. Weak native-playback references and bounded sampled cursor
drift distinguish pause from destructive stop/restart. Both independent release
orders and duplicate events are exercised, together with background horn/panel
requests, current user gain/mute, engine-off and audio-disable changes while
blocked, pending spatial playback, pause before allocation and actual paused
scene destruction.

Run a unique tag so a later run cannot overwrite the failed baseline:

```sh
godot --headless --audio-driver Dummy --path . --script res://qa/vehicle_audio_focus_test.gd -- --vehicle-audio-focus-tag baseline01
```

The candidate uses the same command with a new tag. Marker:
`OROM_VEHICLE_AUDIO_FOCUS_OK`. Report and raw WAVs share
`build/vehicle-audio-focus-<tag>`; preserve the raw stdout log under the same stem.
The report fingerprints the actual source, shipped OGG files and official engine
before and after the run. A headless Dummy driver still mixes real samples; this
is native functional lifecycle evidence, not Android OS event-delivery proof,
subjective loudspeaker listening or Galaxy A35 performance measurement.

## Observed before and after

The unchanged `1e3` Vehicle source failed the identical observer: **33/85 checks**
passed in 38.61 seconds. Propagated application pause/focus events left real engine
PCM audible, with stable-window RMS ranging from 0.0942 to 0.1060 across the two
vehicles. The native playback cursor continued advancing. The raw failed log and
all baseline WAVs are preserved.

The bounded correction passes **85/85 checks** in 21.31 seconds with a clean native
exit. Both release orders and duplicates preserve the existing native decoder
identity while remaining silent until both blockers clear. Every measured stable
blocked window has zero PCM. The longest observed silence acknowledgement across
all candidate cases is 82.628 ms, including the already mixed tail. This is an
observed software-mixer result, not a hard real-device latency guarantee.

Turning the engine off or disabling vehicle audio while blocked prevents a stale
resume burst. Pending spatial horn playback becomes paused without replacement;
background horn/latch requests are discarded. Actual native weak references retire
when a paused vehicle is freed. Current Effects gain and mute survive all releases,
and new allocation while application-paused stays silent until resume.

Independent Python WAV decoding verified all **210** saved baseline/candidate WAV
hashes, sample counts and float-to-PCM16 statistics: 2,347,008 stereo sample frames
at 44.1 kHz. It permits only the documented two-LSB quantization difference and
does not override any native silence assertion. There were no discarded capture
frames. The official executable and each report's source/audio inputs were
unchanged before/after both runs. The baseline takes longer because failed silence
acknowledgements reach their deadline; those run durations are not a performance
comparison.

Only `_update_audio`, `_play_effect` and `_notification` change, with four lifecycle
fields and five small audio helpers. The other 41 existing Vehicle methods,
including all forces, seats, doors, controls and calibrated gauges, remain byte
identical to `1e3`; the pickup source is unchanged. No audio asset or bus gain is
replaced. All raw evidence and its hashes are listed in
`docs/VEHICLE_AUDIO_FOCUS_EVIDENCE.json`.

The unchanged legacy `qa/vehicle_audio_test.gd` and
`qa/rural_pickup_audio_test.gd` remain required integration gates for their existing
RPM, rolling, horn, distance and mute behavior. They were not rerun in this bounded
lifecycle slot; the lead has queued them with the assembled candidate. Android OS
delivery and physical-device listening are not established by this local native
fixture. The cabin's separate full-turn hand-contact failure remains preserved
and belongs to the lead's character/steering correction.
