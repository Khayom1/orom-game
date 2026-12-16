# J4-005: standalone accessible map legend

Original fictional fixtures: three lettered villages, nine schematic points; positions are diagram percentages with no relationship to real geography or actual OROM world coordinates. Supports native checkbox/select/button keyboard and touch controls, ordered text results shared by the visual diagram, live result count, filtered-empty state, and reset. No existing map, stock files or routes affected. No third-party assets.

Serve `tools/jarvis4/j4-005-map-legend` using `python3 -m http.server --bind 127.0.0.1 8000 -d tools/jarvis4/j4-005-map-legend`. Run `node --test tests/jarvis4/j4-005-map-legend/test_map.mjs`. Tests verify filter semantics and marker layout math; not a physical touch, browser-assistive-technology or game integration test. Baseline b4b69a392ca76e466fcdce5cdce02d6bed38a5a1.
