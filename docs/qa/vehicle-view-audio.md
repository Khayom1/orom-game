# Driver's ear, chase camera and street sound

**Scope:** the local district listener. Engine, tire, horn and physical vehicle
contact layers plus wind and birds use one per-visit bus. From an actual cabin
camera (driver, passenger or taxi passenger) the mix fades over ~143 ms to a
1500 Hz, 12 dB/oct low-pass and -20 dB of source gain. The near-source cabin
camera would otherwise add ~14 dB relative to the chase camera. At the chase
camera or on foot the bus is back to unity gain with the effect disabled. No
extra stream, added loop, microphone route, phone processing, Master effect,
wire message or physical change. The bus is removed at district teardown.

**Before/after:** Godot 4.6.3 Linux headless, actual title touch → Solo,
enter authored driver door, same stopped idling car, chase → cabin → chase.
With the wind paused only for the measurement, capture on Master read actual
stereo PCM in real time. Do not use fast fixed-fps for this test. RMS is dBFS;
it is not a calibrated device SPL measurement.

| Car | Original chase / cabin | New chase / cabin |
|---|---|---|
| Opel Astra | -49.41 / -35.12 dBFS | -49.42 / -55.50 dBFS |
| Toyota Corolla | -49.40 / -35.00 dBFS | -49.44 / -55.36 dBFS |

Exterior playback was not boosted. Cabin high-frequency first-difference
energy relative to total energy also fell in the new mix. Checked original
horn/tyre/collision/mute regressions (26/26); new perspective checks 27/27
including return to chase, on-foot, parked passenger and bus cleanup. No
extra emitter or repeated ignition when switching views. Raw captures and
check tallies are summarized in vehicle-view-audio.json. Tests capture the
digital mix, not a Galaxy A35 loudspeaker or an internet session.

Run qa/vehicle_view_mix.gd through the title in an imported project using
the normal QA entry point and fresh user data, or use its unchanged script
as the QA overlay over the exported game (include its world-stress test base).
For comparison against the old build, pass --before after --. Run
qa/yozgand_astra_audio_test.gd for the original physical/voice checks.
