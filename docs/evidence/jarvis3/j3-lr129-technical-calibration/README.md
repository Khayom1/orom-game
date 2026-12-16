# LR-129 | Vehicle calibration audit, detached evidence only

[Read the per-trim report and outcome](verification/REPORT.md).
[Replay the typed comparison](verification/README.md) using official desktop
Godot 4.6.3 and the exact, unchanged [24-vehicle sanitized sibling yard](https://github.com/Khayom1/orom-game/commit/b6a011458cda6d88faa7b4540b2dc9a8e040f846).

This package pins primary and qualified sources, preserves uncertain and
conflicting values, and reports real native simulation observations with
their run conditions. The comparison accepts 13 scoped source/configuration
matches; the other 299 of 312 slots are held, including all real-road
dynamic and acoustic comparability claims. HOLD is not a defect count.
All eight exact trims ran in the virtual fixture. No configuration tuning
is promoted, and no source/stock game or device mounting was attempted.

- [Four western/international trims](primary_west/README.md)
- [Four Niva/VAZ trims](primary_east/README.md)
- [Coupled native powertrain](powertrain/README.md)
- [Loaded chassis, surface, stopping and grade](loaded_chassis/README.md)
- [Native fuel and audio control signals](fuel_audio/README.md)

A measured virtual result and an OEM reference are comparable only if their
trim, load, timing/measurement method and other relevant conditions align.
Prado's last window does not establish a stable top speed; do not equate
its highest observed speed to homologation. No genuine engine recording or
device test is included. No original roster identities, APK, CI, merge or
release artifact is included.
