# J4-001: Tajik UI source lint

Read-only baseline b4b69a392ca76e466fcdce5cdce02d6bed38a5a1. This initial static extraction covers two settings/phone UI source files and preserves file, line and source SHA-256. It treats Cyrillic literals there as candidates, not as a complete inventory; variable-built labels and other files are out of scope. No stock locale or names are modified.

Run: `python3 tools/jarvis4/j4-001-localization-lint/lint.py --repo .`. Use optional `--font /path/to/font.ttf` with fontTools for supplied-font cmap evidence (does not prove Godot's runtime fallback). Use `--catalogs reference.json tajik.json` on UTF-8 flat string catalogs for duplicate/missing/extra keys and placeholder parity. The pinned surfaces use direct literals; tests exercise keyed catalogs synthetically, not as evidence of a shipped translation catalog. Width warnings are character-cell heuristics, not pixel or device measurements.

Tests: `PYTHONDONTWRITEBYTECODE=1 python3 tests/jarvis4/j4-001-localization-lint/test_lint.py -v`. Original tool for OROM; no third-party assets redistributed.
