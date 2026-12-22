extends RefCounted
## Optional, reversible Godot 4 batching for this school's stationary seat meshes.
## Call pack(near_school) once, after add_child(). Do not use when school benches
## individually move, or when they need separate light/visibility ranges.
const DESK_PREFIX := "INT_Classroom / Double desk and two chairs"
const EXPECTED := 12

static func pack(school: Node3D) -> Dictionary:
	if school == null or not school.is_inside_tree() or school.has_meta(&"_orom_desk_batch"):
		return {"active": false}
	var buckets := {}
	var desks: Array[MeshInstance3D] = []
	for node in school.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		# Godot sanitizes '/' and some separators in imported names.
		if not (String(m.name).begins_with("INT_Classroom") and "Double desk and two chairs" in String(m.name)):
			continue
		if m.mesh == null or m.mesh.get_surface_count() != 1 or m.get_child_count() != 0:
			return {"active":false, "reason":"Unexpected desk hierarchy"}
		if m.skin != null or m.material_overlay != null or m.material_override != null or m.get_surface_override_material(0) != null or not m.visible:
			return {"active":false, "reason":"Desk is not an unmodified static visual"}
		if m.visibility_range_begin != 0.0 or m.visibility_range_end != 0.0 or not m.visibility_parent.is_empty():
			return {"active":false, "reason":"Separate visibility settings"}
		var id := "%s:%s:%s:%s" % [m.mesh.get_instance_id(), m.layers, m.cast_shadow, m.gi_mode]
		if not buckets.has(id):
			buckets[id] = []
		buckets[id].append(m)
		desks.append(m)
	if desks.size() != EXPECTED:
		return {"active":false, "reason":"School did not contain twelve eligible desks", "eligible":desks.size()}
	if buckets.size() >= desks.size():
		return {"active":false,"reason":"No shared prototypes"}
	var relative := school.global_transform.affine_inverse()
	var batches := Node3D.new()
	batches.name = "OROM_Desk_Batches"
	school.add_child(batches)
	var groups := 0
	for group: Array in buckets.values():
		if group.size() <= 1:
			continue
		var first := group[0] as MeshInstance3D
		var asset := MultiMesh.new()
		asset.transform_format = MultiMesh.TRANSFORM_3D
		asset.mesh = first.mesh
		asset.instance_count = group.size()
		var bounds := AABB()
		for i: int in group.size():
			var desk := group[i] as MeshInstance3D
			var tr := relative * desk.global_transform
			asset.set_instance_transform(i, tr)
			var one := tr * desk.get_aabb()
			bounds = bounds.merge(one) if i > 0 else one
		asset.custom_aabb = bounds.grow(0.02)
		var batch := MultiMeshInstance3D.new()
		batch.name = "DeskBatch_%02d" % groups
		batch.multimesh = asset
		batch.layers = first.layers
		batch.cast_shadow = first.cast_shadow
		batch.gi_mode = first.gi_mode
		batches.add_child(batch)
		for desk: MeshInstance3D in group:
			desk.set_meta(&"_orom_desk_hidden_by_batch", true)
			desk.hide()
		groups += 1
	school.set_meta(&"_orom_desk_batch", batches)
	return {"active":true, "desk_nodes":desks.size(), "expected_desk_draw_surfaces_before":desks.size(), "expected_desk_draw_surfaces_after":buckets.size(), "multi_mesh_nodes":groups}

static func restore(school: Node3D) -> void:
	if school == null or not school.has_meta(&"_orom_desk_batch"):
		return
	var batches := school.get_meta(&"_orom_desk_batch") as Node3D
	if is_instance_valid(batches):
		batches.hide()
		batches.queue_free()
	for node in school.find_children("*","MeshInstance3D",true,false):
		if node.has_meta(&"_orom_desk_hidden_by_batch"):
			node.remove_meta(&"_orom_desk_hidden_by_batch")
			node.show()
	school.remove_meta(&"_orom_desk_batch")
