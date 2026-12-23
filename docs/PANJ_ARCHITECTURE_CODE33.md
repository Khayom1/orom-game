# Panj architecture visual upgrade (Code33)

Base `f3bbb5aa4d268d22039e072ed7d2a973a8efb625`. Panj optical and exterior-material refinement only. Existing roads, mapped coordinates, base scene meshes, collision shapes and gameplay remain unchanged.

* 339 mapped-quarter buildings (247 dwellings, 92 outbuildings) and six lower-lane houses receive 2,269 fitted windows and 345 fitted door assemblies. Window joinery is recessed into the existing reveals; metal hinges/handles, real sash rails, sill profiles and glazing are modeled in the original near-detail mesh groups. Existing roof forms and eaves remain.
* Panj's opt-in shader adds metric plaster micrograin, mortar relief, timber varnish, roof seam wear, metal fittings and dielectric glass with filtered sky/reflection response. The existing photo textures and atlases are reused. No new purchased assets, texture downscaling, new lights, transparency passes or resolution changes. Other towns keep the original shared shader settings.
* At the civic buildings, the previously authored exterior normal maps and existing glazed window materials receive calibrated near-surface material treatment without replacing architectural geometry, photos, materials or adding surfaces. These improvements remain constrained to Panj.
* The original 145 near-detail mesh groups remain single-mesh batches with their original distance-based visibility and without shadow casting. Internal sash rail faces that would be buried in the wall or neighboring rail are omitted. Total triangles across those groups: Code33 266,287; unoptimized new detail 399,163; final 344,707 (54,456 hidden triangles removed from the revision). The visible new details are preserved; this is not a claim of measured mobile frame-rate improvement.
* 28 revised near-detail cell resources use the same page names, positions and base geometry. The six lower homes are merged into their exact original scene, replacing only `FacadeNear` meshes and enabling the Panj shader parameter. Base geometry, footpath mesh, static collision polygon arrays and node transforms stay equal to Code33.

## Native validation

Godot 4.8 stable: `qa/panj_architecture_quality.gd` passes 547/547 checks with a local baseline extracted from exact Code33. It audits 145 near mesh groups, 9,076 glazing vertices, 43,788 hardware vertices, original base geometry, lower-home collision arrays and visibility/material properties. Optional environment variable `OROM_PANJ_ARCH_BASELINE` points at the baseline resource directory used in a repeat audit.

`tools/panj/merge_near_architecture.gd` documents/automates the lower-house geometry-preserving merge. The quarter near meshes were rebaked with `tools/geography/bake_west.gd` from `game/yozgand/panj-quarter.json`; only the 28 resulting `near_*.scn` resources are modified.

Native headless tests validate resources and scene behavior, not visual appearance on a GPU or an Android frame-rate. Neither Galaxy A35 performance nor Android build compatibility is asserted. The environment has no native WebRTC Linux extension, an independent pre-existing import warning. No multiplayer code is modified.
