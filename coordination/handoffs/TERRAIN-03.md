# TERRAIN-03 — first source handoff, not acceptance

Source parent: frozen02 d3bf3bcb4d3e16728cd85087c41b1dae89dc6108. Own branch `parallel/orom-terrain-banks`; own separate sparse worktree. Read the current branch HEAD for the exact published commit; no self-referential commit hash is invented in this file.

Product files: `game/rural_banks.gd`, `game/terrain_quality_bank_meshes.gd`, `shaders/rural_rushes.gdshader`. All other product files remain identical to02. Reuse existing textures/material architecture. Lead must add the new runtime helper to the shared runtime/asset source manifest if this source is later accepted, regenerating the combined manifest from the actual combined source. Helper does not edit shared manifests.

Review mesh array contracts and the exact source reference hashes in `docs/TERRAIN_QUALITY_BANKS.md`. Native/renderer/art/motion/cost evidence has not run. Additional source preparation is not a passing test. The separate sparse checkout deliberately has no assets/cache; it cannot be used as a complete renderer input until an explicit import/preparation allocation. Do not borrow02 passing images as03 evidence or mutate02's frozen replay checkout.

The root-owned physical water transition remains unresolved and is detailed in the precise proposal. No shared layout, terrain/stream mesh, bridges, goat targets, nature, save, LAN, workflows or source delivery files were edited. Root owns integration/Android/device gates. Source16 remains the accepted APK; this Draft source is not a release.
