# J4-011 contextual mobile HUD

Standalone original prototype plus synthetic regression harness. The V2 changes are based on the published prototype at `04b3f7403dfba379e0029824ae1ece4897c22f4d`. The flex layout lets the header wrap and assigns the stage the space left below it, rather than assuming a 70-pixel header. The header absorbs the top safe-area inset; stage geometry accounts for left, right and bottom insets.

When existing visible zones move with the header, claimed contacts keep their roles and their drag coordinates are rebased. Zones that no longer fit or are excluded by the current mode give up capture; zero-sized stages have no targets. An explicit window resize, blur or backgrounding cancels active contacts rather than carrying them to a new viewport.

The baseline touch model is read-only at `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, `game/touch_controls.gd` lines 113–153 and 174–198. UI modes are fixtures, not new gameplay bindings. No external packages or game integration.

## Reproduction

From the repository root:

    node --test tests/jarvis4/j4-011-contextual-hud/test_hud.mjs
    sha256sum -c docs/evidence/jarvis4/j4-011-contextual-hud/SHA256SUMS
    python3 -m http.server --bind 127.0.0.1 8011 --directory tools/jarvis4/j4-011-contextual-hud

For a local visual check, open `http://127.0.0.1:8011/`. Enlarge browser text or narrow the viewport until the controls in the header wrap: the HUD should start below the wrapped header. Shorten the viewport until the HUD disappears, then restore room. The mode control should still work throughout.

Nine Node tests pass. They cover four portrait/landscape sizes and two safe-area cases, ownership and drag across zones, origin shifts, zero-size rejection of contacts, and actual HTML entry wiring against a synthetic DOM. The entry test simulates header growth with an active press, mode changes, too-small and restored stages, explicit resize, stale events, and backgrounding; the separately served HTML and two modules matched their exact bytes and MIME types on localhost. No live browser render, browser zoom, native Godot, assistive technology or physical multi-touch verification was performed.
