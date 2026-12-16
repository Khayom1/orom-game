# LR-121 A · Native touch laboratory, first slice

An additive Godot project for the start of bundle A. It does not replace the
J4-011 browser fixture, hook stock input, load the OROM world, bind a character,
or use a save, account, remote service or J2 implementation. All GDScript,
geometry and UI copy here were written for this isolated fixture; no external
runtime packages or shipped artwork are included.

## Run

From the repository root, with an existing local Godot binary:

    godot --path tools/jarvis4/lr121-a-native-touch
    python3 tests/jarvis4/lr121-a-native-touch/run_native.py --godot godot
    sha256sum -c docs/evidence/jarvis4/lr121-a-native-touch/SHA256SUMS

The test runner copies only the five project files and native test scene
driver to an isolated temporary directory; it uses temporary configuration and
cache paths and does not edit the source tree. It checks normal project boot
before running the GDScript tests. It never fetches a binary.

In the Tajik lab, start a touch on the lower left and drag farther from the
starting point: no joystick is visible until a movement touch is active.
Small motion is ignored, partial motion walks, and distant motion runs. The
upper and open areas take a separate camera touch. Right-side jump and context
pads each accept a separate tap. The moving dot, heading and action counters
are local witnesses only, not character physics, a 3D camera, or live context
actions. Desktop mouse emulation is single-contact convenience. In a desktop
run, C toggles the mock context gate; Escape cancels current contacts.

## Interface seam

- The router grants one role per contact and one contact per role. A drag
  retains its original role even when crossing another pad. Movement remains
  in viewport axes and has radial deadzone and run hysteresis. Unclaimed
  touches produce no intents.
- The native adapter uses viewport positions for hit testing and the unscaled
  screen delta for look. Device and index form the contact key; emulation is
  separate from real devices. A duplicate down never claims a second role.
- A qualifying button press plus release in the same pad produces a tap
  count; leaving the pad at release, cancellation, or context revocation does
  not activate it. Reflow or an internal gate clears ownership and awaits the
  terminal event so a duplicate down cannot rearm it. Platform pause, app
  focus loss and window focus loss each reset the stream because terminal
  events may be lost. A matching return clears only that gate; input cannot
  start until all lifecycle, visibility and modal gates are open. Terminal
  cleanup cannot generate a tap while blocked. The adapter relies on the
  platform's normal per-contact event order after a new press.
- The adapter configures a rectangular safe region. Desktop uses the viewport;
  the Android/iOS path intersects the platform safe rectangle with the window
  and maps it into the expanded viewport. Empty or too-small geometry denies
  controls. No real device inset measurement is asserted.
- A single consumer drains {move: Vector2, run: bool, look_px: Vector2,
  jump: int, context: int}. Awaiting and modal contacts do not output actions.
  Movement and run are level state; look and tap counts drain once. The
  native adapter's explicit modal gate can suppress all contacts. The
  sample context gate is not authority to change game state. A game consumer
  must revalidate the live target, distance, visibility/occlusion and hands
  at commit time. One side must own sensitivity scaling so a future bridge
  does not apply it again. This receipt does not define a stock/J2 API.

API references checked against Godot 4.6 documentation:
[touch press and cancellation](https://docs.godotengine.org/en/4.6/classes/class_inputeventscreentouch.html),
[screen-space drag delta](https://docs.godotengine.org/en/4.6/classes/class_inputeventscreendrag.html),
[mobile display safe area](https://docs.godotengine.org/en/4.6/classes/class_displayserver.html#class-displayserver-method-get-display-safe-area),
and [app/window lifecycle notifications](https://docs.godotengine.org/en/4.6/classes/class_node.html).

## Observed and held

- Installed **Godot 4.8.stable.official.6b1d9928d** booted the actual isolated
  project headlessly. **77** checks passed, including one deterministic
  **1,600**-step interleaving sweep. The native dispatcher tests send
  synthetic screen press, drag and cancellation events through Viewport on
  the actual loaded scene, with four simultaneous ownership roles, the same
  numeric index on a separate emulated stream, modal/hidden/focus cancellation,
  and late release behavior. The added lifecycle regression uses synthetic
  pause, app focus and window focus notifications in both return orders.
  The parent adapter at `badb14e72cd83151bda7899e79ce3f5b641d9be7` failed
  six cases by emitting jump/context during a blocked interval; the updated
  adapter passed and accepts fresh contacts after recovery. Actual OS
  notification delivery on a device was not observed. The arithmetic tests cover portrait/landscape
  safe regions, analog thresholds, aim sensitivity/bounds and reflow.
- Godot 4.6 APIs were used intentionally; the exact **4.6.3** binary, GPU
  rendering, physical touch, A35 orientation/cutouts, sustained performance
  and stock input integration are **not verified**. The headless run checks
  actual engine execution, not what rendering or physical touch feels like.
- Live contextual checks, short/long press and critical confirmation,
  first/third-person/phone camera transitions and clipping, separate device
  input/performance review, and any J2 handoff remain outside this first
  slice. No APK, CI, protected merge, release or external resources.
