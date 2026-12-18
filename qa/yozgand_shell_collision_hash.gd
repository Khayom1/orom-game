extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var area:Node3D = load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area)
	await physics_frame
	if not area.build_ok: quit(2);return
	var cells := area.get_node("ExteriorOnlyBuildings").get_children()
	var values = {}
	for c in cells:
		for body in c.get_children():
			if body is not StaticBody3D: continue
			for collider in body.get_children():
				if collider is CollisionShape3D and collider.shape is ConcavePolygonShape3D:
					values[str(c.name)]=collider.shape.get_faces()
	if values.size()!=127:printerr("Unexpected shell body count ",values.size());quit(3);return
	var packed:PackedByteArray=var_to_bytes(values)
	var hash=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(packed)
	print("FACADE_COLLISION_HASH=",hash.finish().hex_encode()," cells=",values.size())
	quit()
