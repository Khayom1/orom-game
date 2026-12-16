# j3-012-wet-dry-ground

Dry, wet and puddle geometric samples; generated palette plus engine resources. Puddle is opaque roughness-only mobile fallback, with no screen read, reflection texture, SSR, transparency or water physics. Terrain integration and mobile shader profiling not included.

Original geometry and palette authored for OROM; no external asset, image, font or texture dependency. Use Python 3.10+ to build or validate: `python build.py DIR` or `python build.py DIR --check`. Godot isolated import: copy only runtime payload to an empty project root, not into the existing game.
