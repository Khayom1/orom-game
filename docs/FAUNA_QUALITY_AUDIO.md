# FAUNA-01 — restrained pasture audio

This adds an actual offline animal/hoof layer in the Fauna-owned subsystem.
The nine small assets are **original authored synthesis**, not recordings of
goats, captured performances, or an assertion of breed authenticity. They are
dedicated under CC0-1.0; `assets/audio/fauna/LICENSE.txt` and `manifest.json`
record the recipe URL, license, author, source hash, original float signal,
PCM payload and final WAV hashes. No paid service or new permission is used.
Subjective listening remains **pending** in an environment without audio input.

## Assets and runtime boundaries

`tools/fauna_quality_audio.py` generates three finite bleat-like cues and three
variations each for soft-ground and hard-surface split-hoof contacts. The call
source has a gentle pitch/vowel contour, small irregularity and edge envelopes;
the contact cues are two close original impacts. These are authored design
choices, not measured animal acoustics. No unlicensed external input is hidden
in the recipe. The generator uses only the Python standard library.

| Resource or policy | Bound |
| --- | --- |
| Saved source | 9 mono PCM WAV files, 24,000 Hz, signed 16-bit |
| PCM data / saved WAV bytes | 172,320 / 172,716 bytes total |
| Maximum cue duration | 1.06 seconds before minor playback pitch variation |
| Looping sources / runtime synthesis | None |
| Spatial player pool | At most 4; allocated on first audible event |
| Sample cache | At most the 9 named local assets |
| Simultaneous calls | At most 2; ordinary 6-second herd gap is stricter |
| Per-goat discretionary call gap | 32–55 seconds, deterministic variation |
| Initial per-identity call deadline | 12, 19, 26, 33 foreground seconds |
| Source range | Calls 24 m; hoof contacts 9 m |
| Hoof re-trigger minimum | 130 ms per identity |
| Obstruction queries | One shared ray credit per 120 ms, plus the initial credit |
| Diagnostic event history | Last 16 events |

The pool does not steal an occupied voice. Saturation drops the new event and
increments its diagnostic counter. There is no deferred event queue. Four
existing stable IDs are the entire key space; audio never adds fields to
records, changes needs/positions, or publishes LAN state. Guest audio reads the
authoritative replicated state and local listener position, without becoming
an authoritative simulation.

Discretionary calls are allowed while walking, grazing or briefly withdrawing,
in daylight, without shelter/strong-rain/strong-wind conditions. Drinking,
resting and shelter remain vocally quiet. A source leaving its near set or
audible range fades out. Re-entering a streamed pasture retains the per-ID
cooldowns rather than causing a fresh greeting chorus. Existing finite calls
finish naturally when an ordinary activity changes; the layer adds no looping
night ambience. Hoof events come only from the gait's real touchdown hook;
idle, submerged and distant contacts cannot become a dry hoof cue.

Calls use the existing **Nature** bus; hoof contacts use **Effects**. The layer
never overrides user bus gains and does not touch Music or Voices. Real static
world/vehicle collision blocks the source with a smoothed 13 dB gain reduction
and the player's existing distance low-pass filter. The ray sampler is a
bounded approximation: a short event can finish before its round-robin turn.
It is not a claim of full acoustic propagation or instantaneous per-foot wall
occlusion. It keeps authored attack/release ramps, smooth obstruction changes
and retirement fades; there is no continuous loop needing a loop crossfade.

## Integration interface

`game/fauna_quality_audio.gd` is a child of the Fauna manager:

```gdscript
audio.setup(player, play_audio)
audio.update_context(records, bodies.keys(), conditions, elapsed)
audio.hoof_contact(id, actual_hoof_world_position, actual_speed, surface)
audio.retire_id(id)
audio.shutdown()
audio.playbacks_retired()
audio.diagnostics()
```

The manager calls `update_context` at its existing bounded decision interval,
including on a guest. `play_audio` respects the assembled game's existing
soundscape enabled flag so inspection/smoke fixtures keep their documented
audio scope. The Fauna manager and gait wire these owned hooks. The audio script's own
exit handler stops sources, releases streams and clears its cache. Explicit
capture teardown may also observe `playbacks_retired()`; all retained
observations are weak references. Application pause and loss of focus are
independent blockers. The same native playback and cosmetic clock stay paused
until the application has resumed **and** focus has returned, in either event
order. Duplicate notifications do not restart or replace a cue. Clearing the
last blocker continues its finite remaining samples; no fresh call is invented.

The export preset and root notice are shared, so they were **not edited** by
this work. The integration lead should explicitly include
`assets/audio/fauna/*.json` and `assets/audio/fauna/LICENSE.txt` in the packaged
notices and update the root original-additions text. The WAVs are imported
resources under the existing all-resources export policy. No new third-party
attribution is required for these original CC0 sounds. Full Android packaging
and source-bound export acceptance remain the integration lead's gate.

## Actual native evidence

Run from the source checkout after normal asset import:

```sh
python3 tools/fauna_quality_audio.py --check
/path/to/official-godot-4.6.3 --headless --audio-driver Dummy --path . \
  --script res://qa/fauna_quality_audio_test.gd
```

The current isolated test has **29 checks**. The retained `pause-focus-green01`
attempt passed **29/29** and exited 0 with
`OROM_FAUNA_QUALITY_AUDIO_OK`, without script/native errors or resource leaks.
The actual Godot version was `4.6.3.stable.official.7d41c59c4`, with executable
SHA-256 `f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`
unchanged before/after. The renderer is headless; the actual Dummy audio mixer
still supplies PCM. This is native Linux evidence, not ARM64, phone FPS,
physical loudspeaker acoustics or subjective listening approval.
Run this PCM gate without `--fixed-fps`: its `Engine.max_fps = 60` cap paces
real frames, while accelerated simulation timers cannot define mixer capture
windows. The latest native run took 17.033 seconds of wall time.

The test explicitly stages only cosmetic call deadlines and cue selection to
replay the same asset under each condition. Calls still traverse the production
context scheduler, actual AudioStreamPlayer3D and AudioServer Master mixer.
It does not claim a natural minutes-long call frequency from this fixture.
Hoof contacts are explicitly invoked through their production hook in the
isolated audio test. The main-scene gait/gameplay capture must establish actual
touchdown timing and its recorded native mix separately; this fixture does not
prove that a hoof sound matches a rendered contact in the completed movie.

| Same finite authored cue / actual condition | Observed Master RMS |
| --- | ---: |
| Clear source | 0.015559 |
| Real registered wall | 0.002771 |
| Wall removed | 0.016006 |
| Nature quarter gain | 0.25819 × clear |
| Nature mute | 0 |
| Source at 17 m | 0.000970 |
| Soft hoof after onset correction | 0.000692 |
| Effects mute on hoof | 0 |
| Stable application pause after mixer acknowledgement | 0 |

These values come from the retained 29-check GREEN attempt. Its pause transition is
measured separately from stable silence. The QA retains pre-request PCM and
every transition block, then requires two consecutive silent 512-frame blocks
within a **500 ms monotonic wall deadline**. It preserves the original stable
pause RMS threshold of 0.00001 and also requires a nonempty sample window;
neither a guessed delay nor a discarded post-request tail establishes success.

The ordinary application-pause acknowledgement was observed 83,324 microseconds
after the request in this run. Its first 512-frame block was audible and the
next two blocks were exactly silent; all remain in `pause-transition.wav`.
These are frame-polled AudioServer capture observations, **not measured device
output latency**. The report keeps raw request ticks, per-block receipt times,
sample offsets and levels. `pause-before-request.wav` proves that the source
was audible before the command. The subsequent `paused.wav` contains 10,752
frames with **RMS 0 and peak 0**; the same native playback remained retained
and the cosmetic clock was exactly frozen. Resume produced RMS 0.01952208.

The added lifecycle cases send each notification twice. They retain the native
playback instance ID and weak reference across entry, the first release, and
the final release. Silence is measured while the other blocker remains active.
The final release must produce two consecutive audible 512-frame blocks within
the same 500 ms deadline, followed by a resumed capture with the unchanged
RMS threshold of 0.0002. These are finite observations, not retry-until-pass
loops or replacement calls.

| Notification sequence; each event sent twice | Pause acknowledgement | RMS after first release | Final-release acknowledgement | Resumed RMS |
| --- | ---: | ---: | ---: | ---: |
| PAUSED, FOCUS_OUT, FOCUS_IN, RESUMED | 17,266 µs | 0 | 58,282 µs | 0.020507 |
| FOCUS_OUT, PAUSED, RESUMED, FOCUS_IN | 66,056 µs | 0 | 59,473 µs | 0.021523 |

Both first-release captures contain 10,752 exactly silent frames. In both
orders the cosmetic clock remained unchanged until the last blocker cleared,
and the resumed native playback identity matched the identity before pause.

The finite pool was actually saturated with four native voices. A fifth event
was dropped without changing the active streams/positions. A real wall ray,
distance changes and bus mute/gain were measured in saved engine WAVs. Pause
kept the same native playback and cosmetic clock while its stable captured
mix was silent; resume produced the remaining samples. All 23 saved WAVs were finite,
unclipped and had zero discarded capture frames. Explicit shutdown released
the cache and retired playback references. An independently active new layer
also retired after ordinary world `queue_free()` within the retained
18-frame window, with real frame pacing. This is a small audio-only world with
one active WAV, not the assembled game's ambient/vehicle/fauna mix. Accelerated whole-engine fixtures
observe the weak-reference retirement predicate against a monotonic deadline
before freeing their world; a small count of fast simulated frames alone is
not a mixer-retirement guarantee. The planned complete main-scene capture must
also pass its all-player retirement barrier and clean native exit; an audio
stream in a MovieMaker container alone does not establish audible fauna or
whole-world retirement.

Reports and original mixer WAVs are written to `build/fauna-quality-audio/`.
Their exact hashes, test source hashes and assertion details are in
`results.json`. The root evidence bundle preserves the raw initial failures,
the final native log/receipt and original WAVs; no audio is spliced into a
gameplay video as a replacement for its engine mix.

The latest retained attempt is immutable at
`/workspace/scratch/40da3e340e53/evidence/fauna-audio/pause-focus-green01/`.
It contains `parse.log`, `native.log`, `receipt.json`, the exact test source,
`native-output/results.json`, all 23 original mixer WAVs, source/asset snapshots
and an artifact hash manifest. The preceding failed regression is preserved at
the sibling `pause-focus-red01/`. Earlier attempts were not overwritten. This session evidence path
is separate from the working output directory, which later test runs may
replace.

## Completed source9128 full-main audio

Candidate05 completed100/100 checks with a matching full report/checkpoint,
finalized402-frame AVI and exit0. The actual2bleats/91hoofevents and291 advancing
native playback observations are recorded. All91hoofevents match a supported
stance sole-center marker for the same goat in the same recorded frame;
maximumXZ difference0.0002516544m. This is same-frame marker alignment, not
exact callback-time or renderer-skinned sole proof.

Master probe:1,257,984frames,RMS0.0126972234612574,peak0.135822758078575,
zero discarded. The finalized original movie's stereo48kHz PCM decodes to
1,286,400 finite frames,RMS0.012556179579046142,peak0.13580322265625. These
windows differ and must not be conflated. All6 native playbacks including3Fauna
retire, with manager retirement observed at504ms; main WeakRef clears over
its original6cleanup frames. The strict launcher/source/engine/footer proofs
pass, with a preserved low-disk warning but no engine/script/leak errors.

All30 report and5 launcher hashes match published9128;14 audio runtime/QA/
generator/asset files still match the retained29-check proof. Complete original
AVI/JSON/PNG and read-only audio review are in the final Library packet linked
from `coordination/handoffs/FAUNA-01.md`. No separate sound was spliced into the
movie. Subjective listening and physical-device acoustics remain pending.

## Retained failures and correction

The first runtime parse found an inferred-Variant pitch expression; it was
given an explicit float type. The first complete native run passed 20/22.
It found a real transient problem: a render-frame gain fade swallowed much of
the short soft-hoof onset, producing RMS 0.000048 at the fixture position.
The correction uses the hoof asset's own 3 ms PCM ramp for attack and retains
the ordinary gain/obstruction and retirement fades. The signal was not merely
turned up to pass a threshold; the initial intended base gain is now applied
at playback start.

That run also captured silence while paused and the correct resumed cue, but
its QA incorrectly expected `playing` to remain true for a paused player. The
assertion now checks the same live native playback, `stream_paused`, an
unchanged clock and actual silent PCM. A subsequent QA-local type inference
error was preserved separately; it ran no test and produced no fresh report.
That earlier complete rerun passed 22/22 checks; it is retained as a prior
attempt rather than the current result.

A later integrated native run, `integrated_core_02`, passed 21/22. Its pause
assertion saw RMS 0.00253118 even though the same native playback was retained,
`stream_paused` was true and the clock was frozen. Inspection of its original
`paused.wav` found a queued **512-frame audible transition**, followed by
**11,776 exactly silent frames**. The old fixed 80 ms wait had therefore not
established mixer acknowledgement. The QA-only correction now records that
transition, adds the separate bounded acknowledgement assertion described
above, and checks stable silence afterward. Runtime and assets did not change
for this correction. The first complete run of the corrected QA passed
**23/23**; the failed integrated log, receipt and WAV remain preserved.

That prior 23-check success is retained at the sibling
`pause-transition-attempt1/`. Its acknowledgement observation was **17,068 µs**,
with block receipt times of 16,872, 16,980 and 17,068 µs. The transition consisted
of one audible 512-frame block followed by two exactly silent blocks; its stable
paused capture had 10,752 frames, RMS 0 and peak 0. Those historical figures
remain associated with that exact attempt, not the current 29-check run. The
old `native-output/parse-before.log`, `parse-after.log` and `test-parse.log` in
that attempt are preserved copies of the earlier parse history; that attempt's
actual command logs are its top-level `parse.log` and `native.log`.

The later pause/focus RED run added meaningful native coverage before changing
the single-flag runtime. It passed 26/29 checks. In both interleaved orders, the
first release prematurely unpaused the cue: the retained native playback
produced RMS 0.01780125 and the cosmetic clock advanced while the other blocker
was still active. Separate application-paused and application-focused state
fixes those two failures without changing gains, buses, pool limits, cue
duration or retirement behavior. The first GREEN run passed 29/29.

The third RED failure exposed an assumption in this new scoped QA's ray-budget
assertion: it allowed five queries after thirty timer waits without measuring
the actual physics interval or starting phase. The corrected QA retains the
production 120 ms credit policy and records physics-frame boundaries, tick
rate, elapsed simulation time, wall time, starting ray phase and carried credit.
The GREEN window ran from physics frame 871 to 905 at 60 Hz: 34 ticks, or
0.5666667 simulation seconds, starting at phase 0.0933333 seconds with one credit.
Its six queries meet the unchanged bound of one carried credit plus
`ceil(0.5666667 / 0.12)`, which is six. The RED failure was retained; no runtime
ray budget, silence threshold or original shared QA was changed to pass it.

The numerical results establish signal delivery and technical behavior. They
do not establish that the synthetic bleats are pleasant, sufficiently natural,
or correctly balanced on the owner's phone. Those listening and physical
device acceptances remain open.
