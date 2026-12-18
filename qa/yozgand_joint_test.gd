extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var area: Node3D = (load("res://game/yozgand/yozgand_real.tscn") as PackedScene).instantiate()
	root.add_child(area)
	await physics_frame
	await physics_frame
	if not area.build_ok:
		printerr("area failed")
		quit(1)
		return
	var wrong := 0
	if area.counts.family_interiors != 20 or area.counts.public_sites != 8 or area.counts.source_footprints != 305:
		wrong += 1
	var homes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/yozgand/family_sites.json"))
	var world := root.get_world_3d()
	var checks := 0
	for row in homes["placements"]:
		for key in ["gate_xz","road_join_xz"]:
			var p: Array = row[key]
			var y: float = area.height_local(p[0],p[1])
			var q := PhysicsRayQueryParameters3D.create(Vector3(p[0],y+0.26,p[1]),Vector3(p[0],y-0.45,p[1]))
			var hit := world.direct_space_state.intersect_ray(q)
			if hit.is_empty():
				wrong += 1
				printerr("walk support missing for ",row["address"],"/",key)
			checks += 1
	print("YOZGAND_COUNTS ",JSON.stringify(area.counts))
	print("YOZGAND_SUPPORT ", checks-wrong, "/", checks, " mismatches ",wrong)
	quit(0 if wrong == 0 else 1)
