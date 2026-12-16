# J4-003: standalone accessible interaction icons

12 original paths on a 24×24 grid, supplied in two high-contrast monochrome palettes with Tajik SVG titles and English/Tajik host-UI label data. For icons that stand alone, expose the matching label on the host control; decorative icons beside visible text should be hidden from assistive technology. No font, external asset, or generator dependency. Original work made for OROM; no third-party content or license obligations introduced. Distribution remains subject to the project's terms.

Baseline: b4b69a392ca76e466fcdce5cdce02d6bed38a5a1 (read-only). No game integration or game/device verification.

From repo root: `python3 tools/jarvis4/j4-003-accessible-icons/generate.py`, then `python3 tests/jarvis4/j4-003-accessible-icons/test_icons.py -v`. The standard-library suite checks the full set, names, path vocabulary/arity/bounds, minimum 7:1 palette contrast, active/external content rejection, deterministic bytes and manifest coverage.
