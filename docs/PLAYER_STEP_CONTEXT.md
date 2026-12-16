# LR-005 • Player footfall contact and wet/dry routing

This helper change builds on [e36e9fc7](https://github.com/Khayom1/orom-game/commit/e36e9fc7004dbedf0a9ae48f85ee0e9da1a5d362).
The reproducible defect is in the player event, not the recorded or generated clips.
When the joystick is released in mid-jump, the run cadence threshold falls from
1.30 m to 0.93 m. Previously the already travelled distance could issue a step
with no grounded feet. A stale stride survived a motion reset as well.

## Scope

- Require current solver support and travelled distance before a cadence event.
  Retire incomplete strides in unsupported, seated, swimming and reset states.
  An actual landing remains an independent impact and cannot double the event.
- Full joystick deflection is not a sprint while wading. Use the existing walking
  cadence and gain for the speed-limited shallow-water gait. At actual step
  time, sample the supported endpoint rather than reusing the previous tick's
  location. The extra water query is restricted to emitted contacts.
- No new audio assets, mixer voices, volume overrides, frame timers, LAN calls
  or user permissions. No changes to swimming hand contacts or the separate
  footprint system. Main's existing last-mile terrain/shape routing remains.

## Matched native run · 2026-12-16 UTC

Godot 4.6.3 stable official (7d41c59c4), Linux headless, Dummy, real-time
mixer (not fixed FPS), project physics 60 Hz. Prepared offline inputs are
required. Use the same fixture on both revisions in isolated checkouts:

```sh
godot --headless --audio-driver Dummy --path . --script res://qa/player_step_context_test.gd
```

The test sends touch events through the viewport and keyboard events for the
two edge crossings. The actual capsule collides with two **flat test supports**;
the elevated stream is the production Rural water field near (420,1472.5).
A real Main._step handler and Soundscape mix the selected offline assets.
The remainder of Main (NPCs, settlement, LAN etc.) is not booted. No fake
step, ground flag, programmatic sound trigger, or test-only runtime switch.

| Same 13 checks | Base 6 pass, 7 fail | Player fix 13 pass |
| --- | --- | --- |
| Release after 1.209 m with feet airborne | sand_2.ogg at Y=1.185 m above a floor at Y=1 m | No event |
| Effects buffer through first 25 airborne ticks | 32768 frames; peak 0.0301693 | 36864 frames; all zero |
| Landing and recovery | Two total events, one unsupported | One supported impact, intensity 0.75; PCM peak 0.0523508 |
| Motion reset at 1.130 m | Sand sound at speed zero | No event |
| Dry sprint control | 4.70 m/s, intensity 0.8 | Unchanged |
| Full stick, wading | No contact yet at sample point | Water at 1.45 m/s, intensity 0.42 |
| Leaving creek, X=421.6662 | Water clip on dry side | step_1.ogg on dry side |
| Entering creek, X=421.6462 | Ground signal; Main already corrected the clip | Water signal and clip |

Effects is tapped before user output gain. The 44.1 kHz stereo buffers include
the approach; wall-clock lengths vary under Dummy. Raw WAV re-read: before
30,820 nonzero channel samples through takeoff/flight, after 0; corrected
landing 24,188 nonzero channel samples. This tests silence **only on the
isolated effects bus**, not muting ambience. Both runs had no dropped voices,
no capture overflows, retired playbacks and unchanged sources during each run.

The first diagnostic stopped in the same tick as the last 3D play request and
failed retirement. The matched fixture observes the final tail for 40 physics
ticks before shutdown and retains explicit bounded retirement and source checks.

### SHA-256 receipts

- Player before: `05f7669cb9a63a48a30f951038a6c79ab84917b1c91a407f82b92e686b9c93ac`
- Player after: `096dfe55d867cbbefb54879f371ed8e13a445897679c29d84d5009f0262a80ed`
- Fixture on both: `3122cc402133da362087a58823ec320801227fba57961e461f8b6889997e893c`
- Before report: `1ceb6b922616470eece6ecca5cb7a79edf5bea978ee66b3c561724563ade7f78`
- After report: `90355faf9e64e8a788b8c83988acde631184e1ff4fda875e429bbfe633642109`

The fixture emits `build/player-step-context.json` and
`build/player-step-{air,land}.wav`. Capture lengths and hashes identify
these specific observations; they are not pass thresholds.

## Handoff

Scoped LR-005/LR-034 contact regression only. This does not establish
subjective comfort, naturalness, full-scene CPU/GPU or memory cost,
physical Galaxy A35 performance, or Android release acceptance. Retain
the original gameplay, mixer, rendering, soak and device gates before
integration. No unreviewed change to voice licensing, workflows or APK.

Live inbox checkpoint: `db196ebe264faef58e98dec2f0bcfc5268d7875f`
through LR-035. LR-033 requires the lead's latest handoff check;
LR-034 retains full audiovisual and A35 acceptance; LR-035 changes
parallel capacity only, not this patch's scope.
