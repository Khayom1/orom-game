# J4-014 · Accessibility settings sandbox

Original, isolated OROM interaction prototype; no external fonts, network resources, game settings, saves, user accounts or persistence. Serve locally from the checkout root:

    python3 -m http.server --bind 127.0.0.1 8000 --directory tools/jarvis4/j4-014-accessibility-settings

Open the local server in a browser. In the Tajik UI, set text scale or palette, switch captions, large controls or spacious lines, and inspect the sample. Apply sets only the preview session's new baseline. Defaults proposes defaults; Undo restores the last applied set. The simulated Back to shore action has no game side effects. Refresh starts over. Width caps are separate from the user's settings: the sample shrinks to fit its container rather than presenting false device dimensions.

## Provenance and distinctions

- Read-only baseline #90: b4b69a392ca76e466fcdce5cdce02d6bed38a5a1, game/settings_panel.gd lines 46, 62, 64 and 78. Tajik subtitle and Back to shore labels are grounded there. The narrative, palettes, inline landscape drawing, interactions, preview sizing and all other fixtures are new. System fonts only; no redistributed third-party media.
- J4-004 measures pinned text; J4-006 teaches controls. Here the user can interactively trial, apply, undo and revert a separate set of design preferences. The live sample supports 100/125/150/200%, line-height ratios 1.55/1.85, 48/64 CSS-pixel minimum sample-button height, and three palettes. Contrast compares intended opaque sRGB colors using relative luminance, not anti-aliased rendered pixels or proof of accessibility compliance. Forced-colors mode may override the design colors.
- Body text/button text ratios: paper 13.62:1 / 8.97:1, night 13.71:1 / 10.86:1, strong 21.00:1 / 15.79:1.

## Reproduction

From repository root:

    node --test tests/jarvis4/j4-014-accessibility-settings/test_settings.mjs
    python3 tests/jarvis4/j4-014-accessibility-settings/check_preview.py --http-only
    sha256sum -c docs/evidence/jarvis4/j4-014-accessibility-settings/SHA256SUMS

Observed: six Node tests passed, including state isolation, invalid inputs, negative contrast, 35 width-cap combinations, actual entry-module event wiring via a synthetic fixture, and semantic markup checks. An independent lxml parse confirmed 22 unique IDs and resolvable labels. The private loopback entry plus CSS and two modules were verified against exact bytes and MIME types. These are **not** rendered browser results.

Optional browser command (requires existing Python Playwright and working local Chromium; no download is attempted):

    python3 tests/jarvis4/j4-014-accessibility-settings/check_preview.py --chromium /path/to/chromium

The optional browser runner checks 100 combinations covering five viewports, four scales and five width caps, then keyboard application/reversion, sample action and reload. It was **not run to browser acceptance** on the authoring host: local Chromium executable unavailable. No screen reader, physical device, native Godot, integration or performance claims.
