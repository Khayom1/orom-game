# LR-121 B · Standalone native phone widgets

Tajik weather, clock, and silent music metadata fixtures following the
LR-121 B native phone shell (`c2d0dc3aa2ea2af69f03277b25e4decfc1ebf4bd`).
The three widgets are independent of the game and do not add any
capability to the older phone packages.

- Weather uses a small allowlist and a bounded integer temperature.
- The clock uses only an injected day/minute anchor and a deterministic
  minute counter. It demonstrates midnight rollover without a timezone,
  OS clock, timer, location, or device permission.
- Music provides three invented titles and durations. Previous/next
  cycles a fixed catalog silently. There is no playback, audio asset,
  microphone, or media permission.
- Independent versioned, mock-only typed input shapes fail closed. Data
  can be ready, missing, stale, future-dated, or invalid; unavailable
  status text never displays a stale reading. Ages of 30 minutes
  (weather), 5 minutes (clock), and 60 minutes (music) expire the data at
  the exact boundary. These are fixture choices, not production policies.
- The native controls change the timeline only through dedicated preview
  signals; idle frames do not progress the clock. Hidden or detached
  views reject injected signals. The components have no adapters for
  saves, real data, network, or device features.

## Reproduce

```sh
python3 tests/jarvis4/lr121-b-phone-widgets/run_headless.py --engine godot --expect-version 4.8.stable.official.6b1d9928d
sha256sum -c docs/evidence/jarvis4/lr121-b-phone-widgets/SHA256SUMS
```

The runner imports and boots the exact standalone scene in a disposable
project with isolated XDG data/config/cache, then runs GDScript assertions.
Preinstalled **Godot 4.8.stable.official.6b1d9928d** passed
**457 checks**. The deterministic sweep covers two timelines across
77 minute offsets each; other cases include invalid/cross-source
data, native signal handling, midnight, exact expiry, and detached
views. A disposable mutation that kept values valid one minute too long
was rejected by the regression fixture.

**Not verified:** exact Godot 4.6.3, rendering, touch, device, assistive
technology, actual clock/weather, sound playback, production sources,
save schema adoption, or game integration. This package did not download
or test any other engine build.
