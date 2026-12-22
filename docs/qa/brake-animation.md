# Grounded stop animation
The production character presenter adds a visual-only, nearby grounded braking step. It preserves the support shoe while the other steps into idle, bends the supporting knee within reach, cancels quickly on resumed movement, and leaves special actions and the movement capsule unchanged. No new mesh, animation clip, control, or raycast.

Tests use Godot 4.6.3 Linux desktop and the original packaged rigs; the in-world case begins at the stock Title -> Solo, with ordinary player controls and the existing Farhod schedule. Laboratory stop counts demonstrate the measured foot effect, not overall animation quality or equivalence to another game. No A35 or multiplayer verification.

Evidence: `docs/qa/brake-animation-results.json`.
