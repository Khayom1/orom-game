# j3-013-lighting-references

Three standalone Godot lighting reference scenes on the same original stage. Directional light with shadows off, static ambient and standard depth fog in fog scene; low-cost alternative disables fog and directional light, using ambient/color only. No volumetric fog, sky HDR, world changes or performance measurements.

Original geometry and palette authored for OROM; no external asset, image, font or texture dependency. Use Python 3.10+ to build or validate: `python build.py DIR` or `python build.py DIR --check`. Godot isolated import: copy only runtime payload to an empty project root, not into the existing game.
