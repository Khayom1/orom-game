# TERRAIN-04 — root-only vegetation setup adapter

Prepared18:20UTC,15December2026, from frozen03 2653af23ab81d90a36624dc390f40d8f81cebccc. **PROPOSED ONLY; NOT APPLIED.**

`game/rural_world.gd`, `game/nature.gd` and `game/orchard_lod.gd` remain lead-owned. The exact minimal adapter is to add the helper preload and replace only the current generator setup block in rural_world:

```gdscript
const Vegetation = preload("res://game/terrain_quality_vegetation_meshes.gd")
```

Current block:

```gdscript
	generator.tree_leaf_width=2.3
	generator.tree_leaf_length=1.55
	_tree_meshes=generator._tree_mesh(41508)
	_tree_lods.append(_tree_meshes)
	for detail in [1,0]:
		generator.tree_detail=detail;_tree_lods.append(generator._tree_mesh(41508))
	_grass_mesh=generator._grass_mesh()
	_leaf=generator._leaf_material;_grass=generator._grass_material;_bark=generator._bark_material
```

Proposed replacement, after the unchanged `generator._create_materials()`:

```gdscript
	_tree_lods=Vegetation.tree_lods(41508)
	_tree_meshes=_tree_lods[0]
	_grass_mesh=Vegetation.ground_clump()
	_leaf=Vegetation.leaf_material();_grass=generator._grass_material;_bark=generator._bark_material
```

Keep the following existing root/tip color assignments and `generator.free()`. Keep wind updates, `_tree_instances`, all decoration generation, original LOD class, thirty orchard transforms/colliders, both shadow batches, source scene/lifecycle and original QA unchanged. No Nature source edit is required. Preserve the original bark type and licensed texture. Lead updates the shared manifest after source review.

**Required root decision:** This replaces the already shared rural broadleaf prototype, including generic rural decoration. It does not replace Nature's independent shore Willows/shrubs. An orchard-only replacement would require either extra resident meshes or separately reviewed prototype routing/QA changes; that is outside this helper's authority and not the current proposal. Existing `qa/orchard_lod_test.gd` compares exact mesh/material identity against a reference supplied with world._tree_lods/_bark/_leaf. Do not weaken that assertion to make the candidate pass.

Native buffers, original orchard suite, actual full-scene art/moving LOD/contact and measured frame/RAM budgets are pending. Source math alone does not satisfy them. Leaf-only flutter pins the bark attachment; no branch animation or separately rendered petiole/fruit is claimed. Root must coordinate changed branch/crown geometry with FAUNA04 perch semantics before integration acceptance. No bird path is changed here.

If this exact adapter is rejected, the helper remains an isolated candidate and original product behavior stays intact. Do not report the candidate as present in an APK or the lead integration until the adapter is reviewed, applied by its owner and actually verified.
