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
	var yards:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/yozgand/frontages.json"))
	var fences := 0
	for item in yards.borders:
		var a := Vector2(item.points[0][0],item.points[0][1])
		var b := Vector2(item.points[1][0],item.points[1][1])
		var m := a.lerp(b,.34)
		var tangent := (b-a).normalized()
		var n := Vector2(-tangent.y,tangent.x)
		var y:float=area.height_local(m.x,m.y)+.69
		var s := Vector3(m.x-n.x*.56,y,m.y-n.y*.56)
		var en := Vector3(m.x+n.x*.56,y,m.y+n.y*.56)
		var q := PhysicsRayQueryParameters3D.create(s,en)
		q.hit_back_faces=true
		var hit := world.direct_space_state.intersect_ray(q)
		if hit.is_empty() or str(hit.get("collider").name)!="ClosedShell":
			wrong+=1
			printerr("Missing frontage collision at ",m)
		fences+=1
	if area.counts.exteriors.yard_borders!=yards.counts.frontage_segments or fences!=yards.counts.frontage_segments: wrong+=1
	if area.counts.exteriors.yard_aprons!=yards.counts.gate_aprons or area.counts.exteriors.buildings!=279:wrong+=1
	print("FENCE_SUPPORT ",fences)
	print("YOZGAND_COUNTS ",JSON.stringify(area.counts))
	print("YOZGAND_SUPPORT ", checks-wrong, "/", checks, " mismatches ",wrong)
	quit(0 if wrong == 0 else 1)
