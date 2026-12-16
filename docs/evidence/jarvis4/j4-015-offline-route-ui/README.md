# J4-015 · Offline in-game route prototype

An independent Tajik route planner with seven fictional stops, weighted paths,
a bridge-closure toggle, an isolated stop and a visible ordered route. No
J4-005 legend implementation is reused. The planner is a local demonstration:
it does not read or modify the OROM world, real geography, GPS, game saves,
a live map or a routing service. All geometry and costs are fictional diagram
units, not meters or travel times.

Base: `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1` (read-only #90).
The illustration, copy, graph, UI, algorithm and test fixtures are original
for OROM. No third-party art, fonts, tiles or runtime packages are included.
No additional third-party license is needed for the fixture assets.

## Run at the repository root

1. Serve only the package, using
   `python3 -m http.server --bind 127.0.0.1 8000 -d tools/jarvis4/j4-015-offline-route-ui`.
   Open `http://127.0.0.1:8000/` in a browser on the same host. File URLs
   may not support JavaScript module imports.
2. Select Дарвоза and Мактаб. The route via Боғ and Пул costs 6.
   Toggle Пул баста аст. The detour via Майдон and Осиёб costs 10.
3. Swap direction, select Ҷазира to verify that the stale route disappears,
   then reset. Reset clears both selectors and the closure, and focuses the
   origin. Identical endpoints return zero; a closed bridge cannot be selected
   as a valid endpoint.
4. Use `node --test tests/jarvis4/j4-015-offline-route-ui/test_routes.mjs`
   (tested on Node 24.24.0) and
   `sha256sum -c docs/evidence/jarvis4/j4-015-offline-route-ui/SHA256SUMS`.

## Verification and limits

- Six passing tests cover endpoint selection, swaps, detours, reset, stale
  route clearing, malformed fixtures, empty graphs, missing stops, incomplete
  selection, same stop, inaccessible bridge and unreachable island. All
  98 ordered endpoint/closure cases were compared with an independent
  Floyd-Warshall test oracle. Returned traversals and costs were checked.
- The real app entry module runs against a minimal DOM double in the tests.
  Separately, Python's HTTP server served the exact index and both ES modules
  with HTTP 200 and matching HTML/JS MIME types on loopback. An independent
  HTML parse verified the 12 unique IDs, labels and local entry module.
- The native form controls and live result include a text alternative to the
  diagram. The SVG is decorative and not required to understand the route.
- No live browser rendering, real keyboard, assistive technology, physical
  device, engine, integrated game, vehicle or real-world navigation check is
  implied by these source and simulated interactions.
