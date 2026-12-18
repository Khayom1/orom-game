extends SceneTree

var failures := 0
var tests := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	tests += 1
	if not ok:
		failures += 1
		printerr("FAIL ", what)

func _run() -> void:
	# Transformed fixture tests native reusable OROM art at a non-origin offset
	# on a rotated arrival; no claim about real Panj location from this check.
	var pad: Node3D = (load("res://game/yozgand/panj_civic_arrival.gd") as Script).new()
	var point := Vector3(2816.0, 7.88, 5510.0)
	var back := point - Vector3(3.0, 0.0, 1.0)
	_check(pad.prepare(point, back), "accept valid endpoint")
	root.add_child(pad)
	_check(not pad.built, "destination initially not loaded")
	pad.update_focus(point - Vector3(400.0,0.0,0.0))
	_check(not pad.built, "no distant destination build")
	pad.update_focus(point)
	for i in 64:
		if pad.built: break
		await process_frame
	_check(pad.built and pad.art.size()==6, "native school/hospital/bazaar/reception/pharmacy/shop mounted")
	await physics_frame
	await physics_frame
	_check(near(pad.height_at(point.x,point.z),point.y), "exact endpoint datum")
	var phys := root.get_world_3d().direct_space_state
	for z: float in [-0.025, -0.15, -1.4, -3.5, -5.0, -10.0, -15.0, -23.5, -31.0, -39.5]:
		for x: float in [-2.95, -1.6, 0., 1.6, 2.95]:
			var p := pad.to_global(Vector3(x,0.0,z))
			var probe := PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.28,p-Vector3.UP*0.22)
			var hit := phys.intersect_ray(probe)
			_check(not hit.is_empty() and hit.position.y>p.y-.05,"arrival support %.2f %.2f" % [x,z])
	for k in pad.gates:
		var g: Vector3 = pad.gates[k]
		var h := phys.intersect_ray(PhysicsRayQueryParameters3D.create(g+Vector3.UP*0.35,g-Vector3.UP*0.30))
		_check(not h.is_empty() and pad.contains_position(g), "gate approach %s" % k)
	print("PANJ_TRANSFORMED_DESTINATION ",tests-failures,"/",tests," buildings=",pad.art.size())
	quit(0 if failures == 0 else 1)

func near(a: float, b: float) -> bool:
	return absf(a-b) < 0.001
