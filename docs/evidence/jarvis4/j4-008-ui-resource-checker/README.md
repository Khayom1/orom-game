# J4-008: static UI resource references

Five pinned OROM surfaces at b4b69a392ca76e466fcdce5cdce02d6bed38a5a1: main scene, settings, phone UI/map and touch controls. The checker inventories literal Godot load/preload paths against the pinned Git tree and checks static local scene nodes and ext/subresource IDs. Dynamic strings, inherited/instanced node paths and executable GDScript semantics are not inferred. This does not run Godot or validate translations or typography. No shared runtime edits. Original OROM code, Python stdlib only.

Run `python3 tools/jarvis4/j4-008-ui-resource-checker/check.py --repo .` and `PYTHONDONTWRITEBYTECODE=1 python3 tests/jarvis4/j4-008-ui-resource-checker/test_check.py -v`.
