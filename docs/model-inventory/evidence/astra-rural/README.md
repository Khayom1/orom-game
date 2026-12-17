# Factory-bodied Opel Astra G Classic II (2007), OROM visual review

Three exact signed-by-hash model files in `viewer/models`, along with the existing
isolated Godot viewer and a source-rebuild archive. Extract `viewer/` outside the
main project before opening its `project.godot`. The project excludes `docs/`
and `qa/` from Android exports. No stock vehicle, collision, map or APK changed.

The genuine OROM Main test used the exact **near** model at a temporary static
Chashmasor visitor bay, no ownership/traffic or physics registration. To reproduce,
decompress `Astra.glb.zst` into the root project at
`qa/fixtures/fleet_context/astra-review-near.glb`, import using Godot 4.6.3, then:

```sh
FLEET_STOCK_QUALITY=1 godot --path . --rendering-method gl_compatibility \
  --script res://qa/tajik_fleet_context_probe.gd -- \
  res://qa/fixtures/fleet_context/astra-review-near.glb /tmp/orom-astra-park 4.110 1.709 1.425
```

Native driving is proven only for the separate LR-127 test yard, not regular
OROM Main. The render engine ran in software; no physical device benchmark.
The original authored model and reference obligations are documented in
`source-note.md`. Exact sizes in `model-audit.json` are raw GLBs vs Zstd transport,
not Android frame rate, install size or memory.
