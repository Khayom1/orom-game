# LR-121 A · Native handedness and aim calibration

Standalone Godot Control project with a Tajik hit-board and a one-pass aim
calibration witness. It is independent of the published touch router,
keyboard/gameplay bindings and stock camera. No nodes, code, settings,
proprietary media or runtime assets are imported from those packages.

## Try locally

From the repository root, with an already installed Godot:

    godot --path tools/jarvis4/lr121-a-handedness-calibration
    python3 tests/jarvis4/lr121-a-handedness-calibration/run_native.py --godot godot
    sha256sum -c docs/evidence/jarvis4/lr121-a-handedness-calibration/SHA256SUMS

Toggle **Чапдаст** to swap the physical sides of the four pads. Tap a pad to
see its role, or drag inside **Нигоҳ** to inspect calibrated motion. Change the
**Ҳассосият** slider from 0.25× to 2.5×. **Санҷиши ҳаракат** runs a known
24/−12 screen-pixel example; **Санҷиши такрор** shows that an already
calibrated result cannot be converted again. Choose the portrait or landscape
inset preset to see the projected safe region. The small-region preset hides
the pads instead of shrinking them below their fixture minimum.

## Contracts

- The projection consumes an OS-safe rectangle plus the window and fitted
  content rectangles, all in the same screen axes at the same moment. It
  removes letterbox strips before converting into logical viewport units.
  Inconsistent, empty or out-of-bounds geometry fails closed when no usable
  intersection exists. The demonstrated window and inset rectangles are
  supplied fixtures, not values collected from a handset; a future caller
  must update them after orientation or window changes.
- Mirroring reflects hit rectangles within the projected safety bounds, not
  the whole window, and preserves role, size and vertical location. The four
  pads remain separate and at least 48 logical units wide and high when
  usable. Boundaries are half-open; this is not a physical target-size,
  accessibility compliance or multiple-finger ownership claim.
- The aim boundary accepts finite raw screen-pixel packets with a current
  calibration revision and a strictly increasing local sequence. It converts
  to **calibrated radians** by multiplying the raw delta once by the fixed
  illustrative conversion and selected gain. Old revisions, repeated
  sequences, malformed types, and already-calibrated results are refused.
  A downstream camera consuming these radians must not apply sensitivity a
  second time. This tool computes values; it never moves a camera.

## Evidence and holds

The project booted and passed **65** native/control checks in the installed
**Godot 4.8.stable.official.6b1d9928d** headlessly. The suite covers projection
and refusal, a 480-case seeded mirrored hit sweep, one-pass gain with
revision/replay guards, and the actual scene's signals and synthetic native
Viewport touch and drag input. Its native drag supplies deliberately
different scaled and unscaled deltas and verifies the unscaled one reaches
the calibrator. The runner uses a temporary project copy with separate caches
and does not edit the source checkout.

Exact Godot **4.6.3**, rendered layout, mobile OS insets, real touchscreen
input, A35, assistive technology, live game integration, FPS and latency are
**not verified**. No network, downloads, account/save use, APK, CI,
protected merge, release or paid services.
