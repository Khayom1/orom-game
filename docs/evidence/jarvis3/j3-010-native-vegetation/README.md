# j3-010-native-vegetation

Original visual forms inspired by regional juniper woodlands, Artemisia sage and highland cushion communities described in https://www.mdpi.com/2305-6320/2/1/28 . Stylized, not field-identification models. Vertex COLOR_0 alpha is normalized height/bend weight (0 ground, 1 tip), while default mesh materials stay opaque. No shader, wind simulation or stock foliage changes. Budget 0 texture pixels.

Original geometry and palette authored for OROM; no external asset, image, font or texture dependency. Use Python 3.10+ to build or validate: `python build.py DIR` or `python build.py DIR --check`. Godot isolated import: copy only runtime payload to an empty project root, not into the existing game.
