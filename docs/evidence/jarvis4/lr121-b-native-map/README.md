# LR-121 B · Native offline phone map presentation

This separate Godot fixture shows four invented places in a schematic view
and as native text buttons. Category and “open only” filters update both.
A selected row has a visible focus indicator, an outlined marker, a pressed
button, and textual details. Unknown availability is not treated as open.
A filtered-empty view differs from a source snapshot with no places.
“Open” is fixture data, not an operating clinic, school, shop or park.

Read-only references: #90 `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`
(`game/phone_map.gd`); J4-005 `981e37b876d5e16c5caa281e3d16d63c9290b3b5`
(legend and textual alternative); and J4-015
`9cc1af954a46dd168b4045aa93dc3a8dc8c54e9c` (separate route prototype).
No routing algorithm, real coordinates, player tracking, network, save or
stock project changes. Rendering uses Godot controls, vector shapes, and
the bundled theme font, with no third-party assets.

## Run

From the repository root, using an existing local Godot on PATH:

```sh
sha256sum -c docs/evidence/jarvis4/lr121-b-native-map/SHA256SUMS
python3 tests/jarvis4/lr121-b-native-map/run_headless.py
```

The runner boots an allowlist copy with an isolated home/cache; it does not
edit the source tree or fetch dependencies. For manual use, copy the five
files under `tools/jarvis4/lr121-b-native-map` to a fresh directory and run
`godot --path <copy>` with a display. Select Бунгоҳ, then Бунгоҳи Сафед.
Choose Боғ and “Фақат ҷойҳои кушода” to see the filtered-empty notice.
Reset restores all available fixture rows, not a service or saved setting.

## Proposed read-only presentation seam

`apply_snapshot({schema: 1, revision: int, places: Array})` accepts
only a strictly newer nonnegative revision and at most 24 rows. One row
has a unique ASCII identifier, a short title, one of four declared kinds,
an explicit availability token (`open`, `closed`, `unknown`), and a
finite `Vector2` of normalized **diagram** proportions within [0,1].
A malformed or stale update leaves the previous view intact and explains
the failure in Tajik. Mutating the passed-in or returned dictionary does
not mutate the model. Selection survives a refresh only while still visible;
when its focused row disappears, focus returns to the current filter.
This is not an agreed J2/J4 service schema, camera location, route,
discovery endpoint, reservation, interaction or authority to modify a place.

## Evidence limits

Installed **Godot 4.8.stable.official.6b1d9928d** booted the actual project
headlessly and printed **MAP_PASS 174**. Coverage includes malformed and
out-of-order updates, input/output aliasing, normalized positions, native
Viewport mouse and Enter events, glyph availability, filters and distinct
empty states, matching sketch/text selection, and focus recovery at logical
320×568 and 412×820 viewports. The text legend uses shape words rather than
special characters absent from the tested font.
Exact Godot **4.6.3**, rendered screenshots, real touch, screen readers,
physical A35 performance/insets, and adoption in the OROM game are not
verified. No APK, paid resource, protected merge, remote write or CI action
is part of this receipt.
