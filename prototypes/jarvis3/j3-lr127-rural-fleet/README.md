# OROM LR-127 / LR-128 — isolated vehicle yard

This add-only desktop Godot 4.6.3/Jolt candidate contains 24 fictional
drivable vehicles, three per model. None of its new yard IDs, invented
plates, colors, or regular grid coordinates describe a real person, home,
old car, old save, or a live path. No old roster or lineage rows are
distributed. No engine bay or internal engine meshes.

- Opel Astra G (2007 Polish Astra Classic II 1.6 5MT)
- Mercedes-Benz S-Class (1999 W220 S320 short-wheelbase 5AT)
- Lada Niva 4x4 (21214 1.7 5MT)
- Toyota Land Cruiser Prado 120 (UK Euro IV 4.0 5AT)
- VAZ-2107 (21074-30 1.6 5MT)
- VAZ-2110 (21103 1.5 16V 5MT)
- VAZ-2106 (2106 1.57 4MT)
- Daewoo Nexia (N100 1.5 5MT)

The [clean build and keyboard yard](integration_public/README.md) rebuilds
the original locked art, revised wheel openings, actual powertrain and
chassis, and bounded per-vehicle fuel and condition from source. Keyboard
controls, timing and ground, authoring assumptions, native replay results
and limitations are documented there. See also [the physical chassis
sources](lanes/chassis/SOURCES.md), [powertrain sources and calibrated
deviations](lanes/powertrain/evidence/SOURCES.md), [authored art
verification](lanes/art_revision/README.md) and the [independent coupled
native bench](peer_dynamics/README.md).

The loops use only test-yard actors and state. Local loopback readback is
not multiplayer driving. Nothing installs in the live game or changes
a save. Historical full-Main and device performance (including A35),
production integration, and real-vehicle handling remain unverified.
