# LR-106 · Two source-verified housing proposals for Дебланд

Two distinct places, **six existing roster members and six separate planned beds**. This is only a dry geometry receipt. The homes, collisions, doors, residents, map pins and save changes are **not** present in the running game.

| Home (source ID) | World center X/Y/Z (m) | Gate approach witness X/Y/Z (m) | Existing-family beds |
|---|---:|---:|---:|
| Хонаи Робия · `cha_home_p033` | (255.00, 92.074, 1570.00) | (261.30, 92.05, 1569.95) | 3 |
| Хонаи Сафар · `cha_home_p034` | (238.20, 92.074, 1535.55) | (244.50, 92.05, 1535.50) | 3 |

The exact public #90 cut stays unchanged, including stable site ID `chashmasor`, the three already linked homes and the workshop/teahouse. The separate `a627ebd` roster has ten pending Дебланд households; the eight not listed remain pending. No new claim to land, livestock, vehicle ownership or resident state is part of this package.

The two sites are both on the west side. The approach from Хонаи Сафар deliberately turns south around the separately proposed school rather than running through the school hull. The path reuses verified stock ground, not a new road or flattened placement pad. All 17 historic #38 parking envelopes and the four original #90 parking sites are still reserved. See [PLACEMENT.md](handoff/PLACEMENT.md) for exact geometry, safeguards and the remaining native work.

```sh
python3 -I -B verify_debland.py
python3 -I -O -B verify_debland.py
python3 -I -B verify_debland.py --print-geometry
```

The ordinary and optimized runs print the same frozen [evidence](handoff/evidence.json), and the last command prints the exact geometry JSON. The verifier reads only the pinned local inputs; it doesn't stage assets, patch the game, open a save or run an engine. If the stock study directories move, pass the equivalent paths with tool arguments; exact pins are in [input-lock.json](handoff/input-lock.json).
