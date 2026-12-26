extends SceneTree
## Full integrated checkpoint sweep (not a human driving session/handset benchmark).
var checks := 0
var failures := 0
var visited_m := 0.0

func _initialize() -> void:
	call_deferred("_run")

func _test(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 35:
			printerr("FAIL ", what)

func _run() -> void:
	var area: Node3D = (load("res://game/yozgand/yozgand_real.tscn") as PackedScene).instantiate()
	root.add_child(area)
	await physics_frame
	var c: Node3D = area.corridor
	_test(area.build_ok and is_instance_valid(c), "live route setup")
	if not is_instance_valid(c):
		quit(1)
		return
	_test(absf(c.length_m-7201.34) < 5.0, "full projected route distance")
	_test(c.max_grade <= 0.08, "whole continuous grade")
	var steps: Array[float] = [0., 1., c.length_m-0.075, c.length_m]
	for i in range(55, ceili(c.length_m), 55):
		steps.append(float(i))
	for interval: Vector2i in c.cell_ranges:
		var seam: float = c.station[interval.y]
		if seam < c.length_m - 1.0:
			steps.append(seam - 0.12)
			steps.append(seam + 0.12)
	steps.sort()
	var caps := CapsuleShape3D.new()
	caps.radius=.26
	caps.height=1.68
	var space := root.get_world_3d().direct_space_state
	for s in steps:
		if s < 0.0: continue
		var p: Vector3 = c.point_at(s)
		area.set_visit_focus(p)
		await physics_frame
		await physics_frame
		visited_m=s
		var tangent: Vector3 = c.point_at(s+0.2) - c.point_at(s-0.2)
		var across := Vector3(tangent.z,0.0,-tangent.x).normalized()
		_test(area.valid_visit_position(p), "visit bounds at %.2fm" % s)
		for width: float in [-1.33, 0., 1.33]:
			var foot := p + across*width
			var q := PhysicsRayQueryParameters3D.create(foot+Vector3.UP*1.0,foot-Vector3.UP*.39)
			var hit := space.intersect_ray(q)
			_test(not hit.is_empty() and hit.normal.y > .82 and absf(hit.position.y-p.y)<0.34,
					"road support at %.2fm (lateral %.2fm)" % [s,width])
			if not hit.is_empty() and width==0.0:
				var sh := PhysicsShapeQueryParameters3D.new()
				sh.shape=caps
				sh.transform.origin=hit.position+Vector3.UP*.92
				sh.margin=.015
				_test(space.intersect_shape(sh,1).is_empty(), "clear centerline at %.2fm" % s)
	var panj: Node3D=area.panj
	for i in 64:
		if is_instance_valid(panj) and panj.built: break
		await process_frame
	_test(is_instance_valid(panj) and panj.built and panj.art.size()==6,"actual arrival and six civic buildings")
	if is_instance_valid(panj) and panj.built:
		var e: Vector3 = c.point_at(c.length_m)
		_test(area.valid_visit_position(e) and absf(panj.height_at(e.x,e.z)-e.y)<.025, "seam datum to town")
		for gate in panj.gates.values():
			_test(area.valid_visit_position(gate),"access to Panj landmark")
	# A physically streamed shoulder beyond the legal 39m corridor can
	# predict an inward legal point. It must never become a saved pose.
	var edge:=Vector3(740.333,0.,2852.604)
	area.set_visit_focus(edge)
	await physics_frame;await physics_frame
	var edge_y:float=area.visit_floor_at(edge.x,edge.z)
	edge.y=edge_y
	var edge_ray:=PhysicsRayQueryParameters3D.create(edge+Vector3.UP*2.,edge-Vector3.UP*2.,1)
	var edge_hit:=space.intersect_ray(edge_ray)
	_test(is_finite(edge_y) and not edge_hit.is_empty(),"physically streamed shoulder support")
	_test(not area.valid_visit_position(edge) and area.valid_visit_position(edge+Vector3(-3.6373,0.,1.6644)*.46),"actual invalid shoulder with valid inward prediction")
	print("DISTRICT_ROUTE ",checks-failures,"/",checks," last_station_m=",visited_m, " playable_m=",c.length_m, " grade=",c.max_grade)
	quit(1 if failures > 0 else 0)
