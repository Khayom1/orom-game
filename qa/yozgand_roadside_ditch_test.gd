extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var area: Node3D = (load("res://game/yozgand/yozgand_real.tscn") as PackedScene).instantiate()
	root.add_child(area)
	var c: Node3D = area.corridor
	var d: Node3D = area.get_node_or_null("DocumentedWaterPoints")
	if not area.build_ok or d==null or d.shown!=2:
		printerr("DITCH FAIL ",area.counts)
		quit(1)
		return
	if not d.has_node("ChorsuDitchReach") or not d.has_node("WestFieldDryDrainageMotif"):
		printerr("DITCH FAIL missing evidence classes")
		quit(2)
		return
	var reach: MeshInstance3D = d.get_node("ChorsuDitchReach")
	if reach==null or reach.mesh.get_surface_count()!=1 or reach.get_child_count()!=0:
		printerr("DITCH FAIL geometry")
		quit(2)
		return
	var p: Vector3 = c.point_at(4288.0)
	area.set_visit_focus(p)
	await physics_frame
	await physics_frame
	var passes:=0
	for z: float in [4278.,4281.,4284.75,4287.,4290.61,4294.,4298.]:
		var at:Vector3 = c.point_at(z)
		var t:Vector3 = c.point_at(z+.25)-c.point_at(z-.25)
		var side:=Vector3(-t.z,0.,t.x).normalized()
		for x: float in [-2.4,0.,2.4]:
			var foot:=at+side*x
			var q:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.5,foot-Vector3.UP*.4)
			var h:=root.get_world_3d().direct_space_state.intersect_ray(q)
			if not h.is_empty() and h.normal.y>.82: passes+=1
	print("CHORSU_DITCH ", JSON.stringify(area.hydro_count), " lane support ",passes,"/21")
	quit(0 if passes==21 else 3)
