# Rustam R7E, detached Godot review asset

A compact animated review of fictional OROM baker Rustam. **Not accepted for final close-up art or production use.** No world, production controller, export preset, or stock asset receives this model. This folder has `.gdignore` and should remain outside the game's runtime resource scan. No owner reference photos are included.

## Reassemble

Download both numbered ZIP parts, `manifest.json` and `assemble.py` into one directory. Run `python3 assemble.py` there. It verifies the two parts, the combined ZIP and its only GLB member before writing `OROM-Rustam-R7E-Godot-review.zip`. The parts are separate only for file transport; they are not two models. The restored archive is 16,523,876 bytes; the inner file requires a Godot version supporting `EXT_texture_webp` (tested with official 4.6.3). No promise of support in other engines or viewers.

## Evidence and limits

- 39 skinned mesh instances; 22 bones; 4 s idle and 0.8 s walk; all ten Godot-decoded texture hashes match the uncompressed-image control, including the 4K maps.
- Detached headless sole/controller evidence: exact PNG and WebP motion comparisons, including 6,380 matched bone samples. [Independent variable-speed fixture](https://github.com/Khayom1/orom-game/commit/d081ee7440b82f55adca0fde0d230e0df2f525e8) independently replayed byte for byte.
- Isolated Godot 4.6.3 Mobile/Vulkan software renderer: all 14 settled A/B views match pixel for pixel. Collar and cuffs improved. Eye gaze, hair response and near-photographic quality remain held. No physical Android, gameplay, FPS or APK result.
- Anatomy derived from [Blender Studio Human Base Meshes v1.4.1](https://projects.blender.org/blender/blender/commit/4c4293010c2e21122b54681cd22556b727efbb11) by Dan Ulrich and collaborators (CC0). Base skin detail incorporates generic [Kent Trammell / CG Cookie Skin Stamps](https://studio.blender.org/training/realistic-human-research/reprojection-sculpt-layers/) (CC0). Original geometry, styling and wardrobe adaptations are for OROM; no third-party game assets or reference likeness were used.
