# J4-002: standalone touch layout

From the repo root, serve the prototype with `python3 -m http.server --bind 127.0.0.1 8000 -d tools/jarvis4/j4-002-touch-layout` and open the local server. The three buttons visualize independent pointer capture for movement, look and interaction; they are not gameplay, nor do they change stock bindings. Native button focus/keyboard activation supported. CSS environment safe-area insets apply when reported by the browser.

Run `node --test tests/jarvis4/j4-002-touch-layout/test_layout.mjs`. Bounds, overlap, bad dimensions and the multi-pointer state machine are automated synthetic tests, not physical touch evidence. Baseline b4b69a392ca76e466fcdce5cdce02d6bed38a5a1. Original OROM code, no external assets or packages.
