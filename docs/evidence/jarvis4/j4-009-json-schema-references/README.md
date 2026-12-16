# J4-009: deterministic JSON settings/reference utilities

The actual scoped JSON input is the phone settings subsection read by `game/phone_store.gd:16–24`; example extracted from its exact default at line 6 and app IDs verified against `game/phone_ui.gd:6–15` on b4b69a392ca76e466fcdce5cdce02d6bed38a5a1. The strict portable checker is intentionally stricter than the game's fallback/clamping; it does not validate the complete save or change the runtime. No private game state, media, calls, household, world, or asset manifest touched. Original OROM code, stdlib only.

Run `python3 tools/jarvis4/j4-009-json-schema-references/ui_json.py docs/evidence/jarvis4/j4-009-json-schema-references/phone-settings.json --repo .` and `PYTHONDONTWRITEBYTECODE=1 python3 tests/jarvis4/j4-009-json-schema-references/test_ui_json.py -v`. Omit the filename to emit the exact baseline defaults.
