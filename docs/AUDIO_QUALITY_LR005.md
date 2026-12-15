# Contextual audio repairs and acceptance boundary — LR-005

The owner's new request requires actual listening in addition to technical
checks. The accepted15aa5d2 engine movie was opened through the supported video
review workflow:41.2s, H264/AAC, with a real audio track. The tool explicitly
reported that this model environment cannot receive audio input. No subjective
claim that the game sounds pleasant, natural or professionally mixed follows
from the measurements below. Auditory acceptance remains pending.

## Reproduced runtime defects and changes

| Actual defect | Change and evidence |
| --- | --- |
| The12-slot effects ring stopped its cursor even when another voice was idle. A new footstep could cut a bird/door tail. | Reuse an actually idle slot. Preserve two slots for interactive door/impact events; never hard-cut an occupied effect. At the fixed12-voice limit, count and drop a newly masked event. A live native pool test first failed both assertions, then passed them after repair. |
| The NPC lip-sync capture tapped the whole Voices bus, also used by received LAN PCM. | A dedicated NPCSpeech child sends into the same user-controlled Voices parent. Its capture now measures only the actual local line. A test call tone formerly drove NPC energy0.233; after correction it is exactly0. The actual shipped Tajik line still drives energy0.106. No microphone is created for this test. |
| Spatial effects and speech ignored intervening physical walls. | Two bounded collision rays per120ms update smooth12dB obstruction gain and the existing3D low-pass cutoff. An actual registered wall now attenuates the same shipped bird call; removing it restores the source. This is approximate obstruction, not acoustic propagation. |
| Phone music bypassed the global Music controls through Master. | PhoneOfflineMusic now uses Music while preserving the independent handset gain. The actual main-scene mixer passes14 tests, including real passenger boarding. Global mute and seated mute have RMS0; quarter global gain is0.24987×; both quarter gains produce0.06272×. See [PHONE_AUDIO.md](PHONE_AUDIO.md). |

The effects pool stays at12, uses its existing cached streams and ignores
sources beyond the actual32m maximum listening range. It does not allocate an
unbounded queue or stop a currently audible tail. Busy-crowd dropping is a
deliberate bounded mix policy, with counters rather than a claim that every
distant footstep is simultaneously audible.

The obstruction sampler performs at most two rays each120ms across13 possible
sources. In a saturated scene an emitter may wait about0.84s; a short footstep
can finish before its turn. This known approximation is not advertised as
instant per-event occlusion. Gain changes are smoothed instead of stepped. The
12dB scalar is only one part of attenuation; high-frequency calls are further
reduced by the lower cutoff. No claim of measured physical-wall acoustics is
made. Local source distance, normal user bus controls and pause/resume remain.

## Genuine mixer verification

`qa/audio_context_test.gd` uses AudioServer PCM, actual AudioStreamPlayer3D
sources and an actual physics wall. It passes9 tests with source hashes stable.
The explicitly labeled oscillator tests unrelated call routing; it is not a
recorded human or a claim of a live microphone session. Bird and Tajik speech
use the existing shipped, licensed files.

| Same recorded bird / same location | Actual Master PCM RMS |
| --- | ---: |
| Clear path before repair |0.00104224 |
| Wall before repair |0.00104224 |
| Clear path after repair |0.00104224 |
| Wall after repair |0.00001545 |
| Wall removed after repair |0.00104224 |

Final reports and actual short mixed WAVs are in `build/audio-context.json` and
`build/audio-context-{clear,wall,reopened}.wav`. The initial diagnostic capture
used a0.3s QA buffer but intentionally waited0.55s before sampling, causing
discarded capture frames; the actual test buffer was corrected to1s. This does
not change any runtime microphone/network buffer. That failure and initial
resource-retirement warning remain preserved with the before log. Final native
execution exits0 without engine errors or resource leaks.

The retained real conversation gate passes6 checks, decodes all121 shipped
voice files and still verifies speaker position, ordered reply/subtitle,
footstep isolation and outside-path rejection. Its dedicated-channel assertion
now requires the explicit NPCSpeech→Voices parent route, rather than merely
allowing any different bus.

Phone mixer14, retained Phone50 and all121 existing Python pipeline tests also
passed locally. Exact-source Android/audio/movie checks are separately required
by the final workflow. Fixed simulation is not used for native mixer tests.

## Category audit and remaining sound work

| Category | Actual implementation and remaining boundary |
| --- | --- |
| Sand, gravel, ground, wood | Ground/support classification routes spatial short clips; source intensity/variation and finite voice budget are active. Ground clips are authored synthesis; natural recording quality has not been listened to here. |
| Jump/landing | The physics landing event selects the actual surface and bounded strength; visual jump gates and new actual mixed gameplay capture cover it. |
| Water strokes/splash/stone | Evaluated hand contacts use the real local surface; the free hand works while carrying a stone. Physical stone impacts/skips/ripples feed spatial effects. Shallow wading and deep strokes no longer use underwater distance footsteps. |
| Lake/wind/birds | Existing licensed field recordings, actual inland lake attenuation and wildlife call positions remain. The full quoted licensing/manifests are unchanged. |
| Rain/leaves/night/room | Original authored offline loops follow actual weather/daylight/roof state with fades. No claim of a new field recording or measured room acoustics. |
| Engine/tyres/brakes/horn/panels | Existing actual RPM/load/rolling/panel/horn mixer tests remain; source loops are original authored audio. Car rain-on-glass is not a separately recorded material layer. |
| NPC voices |121 clips still derive from one Meta MMS-TTS-TGK voice under CC BY-NC4.0. Register changes do not make six natural performers; commercial replacement and native-listener review remain necessary. |
| Phone/music/calls | Main/phone gain routing is corrected; optional music remains off until Play. Actual LAN PCM and permission lifecycle remain. A standalone dashboard-radio UI, ringtone/message chime and AEC are not claimed. |
| Creek and farm animals | The stream has local physical water events; there is no distinct continuous creek field recording. Goats have no authored vocal/hoof layer yet. These gaps are retained explicitly, not replaced with unrelated recordings. |

A separate numerical decode of12 actual loop assets found no samples at digital
clipping and maximum DC/RMS0.001081. All ambience seam steps were below their
own99th-percentile adjacent derivative. Tyre seams were1.20× and1.66× their
derivativeP99; this is not proof of an audible click. No asset was silently
replaced or declared high quality from those numbers. The report retains file
hashes in `build/audio-loop-analysis.json`.

No external audio service, voice cloning, production key or new permission was
introduced. The new logic is original project code and uses existing licensed
assets. Complete subjective listening, physical-device acoustics and the
remaining contextual layers are still required before accepting all of LR-005.

## Engine references

- [Godot4.6 audio buses](https://docs.godotengine.org/en/4.6/tutorials/audio/audio_buses.html): child-to-parent routing and retained user gain.
- [AudioEffectCapture](https://docs.godotengine.org/en/4.6/classes/class_audioeffectcapture.html): actual PCM ring-buffer capture.
- [AudioStreamPlayer3D](https://docs.godotengine.org/en/4.6/classes/class_audiostreamplayer3d.html): spatial attenuation and low-pass properties.
