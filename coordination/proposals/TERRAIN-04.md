# TERRAIN-04 — root-only vegetation setup adapter

Prepared18:20UTC,15December2026, from frozen03 2653af23ab81d90a36624dc390f40d8f81cebccc. First source checkpoint b5e054dec8e6641bcc350ff01eb4f9f5256ddc7d preserved the proposal only. **LEAD-TERRAIN-017/comment7745451144 explicitly authorized this exact single-preload/setup replacement. ACK052/comment7745509795 precedes its application in the isolated04 branch.** Native/art/cost acceptance and root integration remain pending.

Only the exact following `game/rural_world.gd` preload/setup block is delegated under017. All other rural_world code, `game/nature.gd` and `game/orchard_lod.gd` remain protected. The applied minimal adapter adds the helper preload and replaces only the current generator setup block:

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

**Root decision017:** Replace the already shared rural broadleaf prototype, including generic rural decoration. It does not replace Nature's independent shore Willows/shrubs or Settlement's separate seed18043 garden prototype. An orchard-only replacement would require either extra resident meshes or separately reviewed prototype routing/QA changes. Existing `qa/orchard_lod_test.gd` compares exact mesh/material identity against a reference supplied with world._tree_lods/_bark/_leaf. That assertion is unchanged.

Native buffers, original orchard suite, actual full-scene art/moving LOD/contact and measured frame/RAM budgets are pending. Source math alone does not satisfy them. Leaf-only flutter pins the bark attachment; no branch animation or separately rendered petiole/fruit is claimed. Root must coordinate changed branch/crown geometry with FAUNA04 perch semantics before integration acceptance. No bird path is changed here.

This remains an isolated candidate, not an accepted APK or lead integration. Reverting just the approved preload/setup block restores its prior prototype routing; do not delete old evidence or change its source labels.

### Bird dependency inspection

At this candidate's inherited source, `bird._choose_next()` obtains perches only from `living_world.bird_perch_point(index)`. That function uses `lodges.marker_perches`, or a shore ground fallback. Lodges creates those markers on its porch rails alongside actual rail colliders; no code reads rural_world._tree_lods, generated branch geometry or orchard anchors. The approved adapter changes none of those provider/marker/collider paths. This is a source dependency finding, not a new physical contact pass. FAUNA04's current revised bird helper must still confirm the same provider semantics through root and run its actual support/landing fixtures with the combined candidate.

Inspected unchanged SHA256: bird8bd79d38f767e0760357de83ba9f15a76fc0e424014027e89dd15e828bd4e88b; living_worldb87034384ffcc3ee8047a8a82bd87cbbdf52fcc32e27c62367ba772ccdeeb89b; lodgesfe6faa0695bb13b6049da37cf3fad2297b6138eeead3feaa30f1e8230fbe4e0e; settlementdbd8a08d47e4e65a70887cf8527ac26c4804fb696d23a078b6ef5e9e5a82b79d. No bird or perch implementation is edited.


### Source dependency confirmation and remaining resource preparation

FAUNA-LEAD-047/comment7745813417 independently confirms current birds still use the Lodge-rail/shore-ground providers above, not generated rural crowns. No bird adapter is required for this source change. This is not an actual combined landing/toe-contact pass.

LEAD-TERRAIN-019 authorizes additive meaningful observation preparation while c0 product and017 adapter stay intact. The new owned fixtures/controller are described in docs/TERRAIN_QUALITY_VEGETATION.md. The04 checkout still lacks assets/imports. A future exact-source private-copy approval can use the identical assets Git tree0b16674d02a01348c50674db7c2f2af5ddd51376 and verified02 original raw/cache bytes, with independent inodes, no hardlinks/symlinks, no editor/shader cache, full byte hashes and no engine. No copy is performed by this proposal. All execution requires a separate fresh named GO after actual previous release; exact full plans follow publication of this additive checkpoint.
