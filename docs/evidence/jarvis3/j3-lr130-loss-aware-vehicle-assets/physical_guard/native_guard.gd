extends SceneTree

const Adapter := preload("res://runtime/stage/stage_adapter.gd")
const Gate := preload("res://runtime/stage/seat_gate.gd")
const Chassis := preload("res://runtime/chassis/road_chassis_3d.gd")
const StageVehicle := preload("res://runtime/stage/stage_vehicle.gd")
const SAMPLE_TICKS := [1, 31, 61, 91, 121, 151, 181, 211, 241, 271, 301, 331, 361, 391, 421]
const FAR_CHANGES := [41, 101, 161, 221, 281, 341, 401]
const EXACT_WHEEL_IDS := ["front_left", "front_right", "rear_left", "rear_right"]

var adapter: Adapter
var stage: Node3D
var gate := Gate.new()
var actors: Array[StageVehicle] = []
var active_walls: Array[StaticBody3D] = []
var records: Array[Dictionary] = []
var faults: Array[String] = []
var checks := 0
var effect := ""
var last_far := false
var blocker_code := ""
var blocked_restore := false
var live_demo: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok and not faults.has(label):
		faults.append(label)

func vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func pose(t: Transform3D) -> Dictionary:
	return {"origin_m":vec(t.origin),"basis":[vec(t.basis.x),vec(t.basis.y),vec(t.basis.z)]}

func box(parent: Node3D, label: String, at: Vector3, dims: Vector3, layer: int, mask: int = 0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	body.collision_mask = mask
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = dims
	var collider := CollisionShape3D.new()
	collider.name = "WitnessShape"
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	return body

func frames(n: int) -> void:
	for _i in range(n):
		await physics_frame

func relative_local_transform(n: Node3D, owner: Node3D) -> Transform3D:
	var t := n.transform
	var ancestor := n.get_parent()
	while ancestor != null and ancestor != owner:
		if ancestor is Node3D:
			t = (ancestor as Node3D).transform * t
		ancestor = ancestor.get_parent()
	return t

func native_shape_inventory(car: StageVehicle) -> Dictionary:
	var local_shapes: Array[Dictionary] = []
	var nested_collision_objects: Array[Dictionary] = []
	var unresolved_polygons: Array[String] = []
	var queue := Array(car.get_children())
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		queue.append_array(n.get_children())
		if n is CollisionObject3D:
			nested_collision_objects.append({
				"path": String(car.get_path_to(n)), "class": n.get_class(), "collision_layer": n.collision_layer,
				"collision_mask": n.collision_mask,
			})
		if n is CollisionPolygon3D:
			unresolved_polygons.append(String(car.get_path_to(n)))
		if n is CollisionShape3D:
			var collider := n as CollisionShape3D
			var data := {"path":String(car.get_path_to(n)), "disabled":collider.disabled,
				"shape_type":collider.shape.get_class() if collider.shape != null else "null",
				"local_pose":pose(relative_local_transform(collider,car)),
			}
			if collider.shape is BoxShape3D:
				data["size_m"] = vec(collider.shape.size)
			local_shapes.append(data)
	var count := PhysicsServer3D.body_get_shape_count(car.get_rid())
	var native_types := []
	for i in range(count):
		native_types.append({"native_enum":PhysicsServer3D.shape_get_type(PhysicsServer3D.body_get_shape(car.get_rid(), i)),
			"local_shape_pose":pose(PhysicsServer3D.body_get_shape_transform(car.get_rid(), i))})
	return {
		"rigid_mask":car.collision_mask,"rigid_layer":car.collision_layer,"road_query_mask":car.road_query_mask,
		"mass_kg":car.mass,"inertia":vec(car.inertia),"center_of_mass_mode":car.center_of_mass_mode,
		"center_of_mass_local_m":vec(car.center_of_mass),"ccd":car.continuous_cd,
		"shape_nodes":local_shapes,"extra_collision_objects":nested_collision_objects,
		"extra_collision_polygons":unresolved_polygons,"native_shape_count":count,"native_shape_types":native_types,
	}

func ray_info(car: StageVehicle) -> Dictionary:
	var space := car.get_world_3d().direct_space_state
	var p := car.global_position
	var top := p + Vector3(0.0, 3.3, 0.0)
	var bottom := p - Vector3(0.0, 2.0, 0.0)
	var body := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, bottom, 2))
	var road := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, bottom, 1))
	return {
		"body_ray_is_self":body.get("collider") == car,
		"roof_hit_local_m":vec(car.to_local(body.position)) if not body.is_empty() else [],
		"roof_hit_normal":vec(body.normal) if not body.is_empty() else [],
		"body_shape_index":body.get("shape", -1),
		"road_ray_is_witness_plane": is_instance_valid(road.get("collider")) and road.collider.name == &"ProtectedRoad",
		"road_y_m":float(road.position.y) if not road.is_empty() else 999.0,
	}

func see_mesh(car: StageVehicle) -> Dictionary:
	var total := 0
	var visible := 0
	var visibility: Array[String] = []
	var resource_paths: Array[String] = []
	var queue := Array(car.get_children())
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		queue.append_array(n.get_children())
		if n is MeshInstance3D:
			total += 1
			if n.is_visible_in_tree():
				visible += 1
				visibility.append(String(car.get_path_to(n)))
				var mesh: Mesh = (n as MeshInstance3D).mesh
				if mesh != null:
					resource_paths.append(mesh.resource_path)
	visibility.sort()
	resource_paths.sort()
	return {"mesh_nodes":total, "visible_mesh_nodes":visible, "visible_mesh_paths":visibility,"visible_mesh_resources":resource_paths}

func wheel_snapshot(car: StageVehicle) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for w: Dictionary in car.get_telemetry().get("wheels",[]):
		rows.append({
			"id":w["id"], "support":w["grounded"], "center":vec(w["center_local_m"]),
			"load":w["load_n"], "mu":w["mu"], "deflection":w["compression_m"],
			"pressure_slip_fixture_ratio":w["slip_ratio"], "omega":w["omega_rad_s"], "steer":w["steer_rad"],
			"surface":w["surface_id"], "tire_f_long":w["longitudinal_force_n"], "tire_f_side":w["lateral_force_n"],
		})
	return rows

func kinematic(car: StageVehicle, tick: int) -> Dictionary:
	var ds: Dictionary = adapter.observe(car)
	var tsh: Dictionary = car.get_telemetry()
	return {
		"tick":tick, "pose":pose(car.transform),"velocity":vec(car.linear_velocity),"angular":vec(car.angular_velocity),
		"condition":ds["condition_factors"], "condition_revision":ds["condition_revision"],
		"fuel_ml":ds["fuel_ml"], "fuel_type":ds["fuel_type"],"permission":ds["drive_permission"],"odometer_mm":ds["odometer_mm"],
		"hold":ds["hold"],"engine_running":ds["engine_running"],"gear":ds["gear"],"rpm":ds["engine_rpm"],
		"engine_load":ds["engine_load"],"audio_load":ds["audio_load"],"audio_overrun":ds["audio_overrun"],
		"output_total_torque":ds["applied_total_wheel_nm"],"proposed_total_torque":ds["proposed_total_wheel_nm"],
		"wheel_spin":ds["wheel_spin_rad_s"],"native_applied_slots":Array(tsh["wheel_torque_nm"]),
		"wheel_snapshot":wheel_snapshot(car),"hull_contacts":ds["hull_contacts"],"grounded_count":ds["contact_count"],
	}

func integrity(car: StageVehicle, row: Dictionary, label: String) -> void:
	var sg: Dictionary = row.shape
	var shapes: Array = sg.shape_nodes
	ck(shapes.size() == 2 and sg.native_shape_count == 2 and sg.extra_collision_objects.is_empty()
		and sg.extra_collision_polygons.is_empty(), label + " physical compound has exactly 2 native hull entries, no visual collision objects")
	if shapes.size() == 2:
		ck(shapes[0].path == "LowerCollision" and shapes[1].path == "UpperCollision"
			and not shapes[0].disabled and not shapes[1].disabled
			and shapes[0].shape_type == "BoxShape3D" and shapes[1].shape_type == "BoxShape3D",
			label + " two enabled native body boxes")
	ck(sg.road_query_mask == 1 and sg.rigid_layer == 2 and sg.rigid_mask == 3 and sg.ccd, label + " exact stock-independent collision convention")
	ck(row.rays.body_ray_is_self and row.rays.road_ray_is_witness_plane and absf(row.rays.road_y_m)<0.00005, label + " native roof and separated road layer")
	var n: Array = row.wheels
	var names: Array = []
	var total := 0.0
	for w: Dictionary in n:
		names.append(w.id)
		total += float(w.load)
	ck(names == EXACT_WHEEL_IDS and row.contacts == 4 and absf(total - car.mass * 9.81) < car.mass * .35,
		label + " all four actual grounded tire supports")
	ck(row.seat_in.ok and row.seat_out.ok and row.seat_in.authority == "detached_camera_controls_only",
		label + " real supported external door capsule and legal virtual release")

func static_stage(car: StageVehicle) -> Dictionary:
	var local_gate := Gate.new()
	var entry := local_gate.enter(car)
	var exit := local_gate.exit(car)
	var obs := adapter.observe(car)
	return {"shape":native_shape_inventory(car),"rays":ray_info(car),"wheels":wheel_snapshot(car),
		"contacts":obs["contact_count"],"seat_marker_m":vec(car.seat_marker_local()),"seat_in":entry,"seat_out":exit,
		"condition_factors":obs.condition_factors,"trim_id":obs.trim_id,"model_id":car.model_key}

func negative_probe() -> void:
	if actors.is_empty():
		return
	var a := actors[0]
	if effect == "visual_collider":
		var vis := a.find_child("FleetVisual", true, false)
		if vis is Node3D:
			box(vis, "ForbiddenArtHittable", Vector3(0,3.0,0), Vector3(.25,.42,.25), 2)
		else:
			ck(false, "negative could not locate baseline visual root")
	elif effect == "shape_edit":
		var ch := a.get_node("LowerCollision") as CollisionShape3D
		var edited := (ch.shape as BoxShape3D).duplicate() as BoxShape3D
		edited.size += Vector3(.18,0,0)
		ch.shape = edited
	elif effect == "no_tire_support":
		a.road_query_mask = 0
	elif effect == "seat_pose":
		var seat := a.find_child("DetachedDriverSeat", true, false)
		if seat is Marker3D:
			seat.position.x = absf(seat.position.x)
		else:
			ck(false, "negative could not locate baseline seat marker")

func independent_block_test(a: StageVehicle) -> void:
	var seat := a.seat_marker_local()
	var width: float = a.get_vehicle_spec().dims.x
	var obstruction_position := a.to_global(Vector3(-width*.5-.81,0,seat.z))
	obstruction_position.y = .92
	var obstruction := box(stage,"DefinedDoorObstruction",obstruction_position,Vector3(.24,1.8,.4),4,0)
	await frames(4)
	var q := gate.enter(a)
	blocker_code = q.code
	ck(not q.ok and q.code in ["DOOR_APPROACH_OCCUPIED","DOOR_CORRIDOR_OBSTRUCTED","DOOR_ENDPOINT_OCCUPIED"],
		"negative actual obstacle denies outer capsule regardless of visible state")
	obstruction.queue_free()
	await frames(4)
	var restored := gate.enter(a)
	blocked_restore = restored.ok and gate.exit(a).ok
	ck(blocked_restore, "removing actual obstacle restores admitted/exit virtual controls")

func execute_motion() -> void:
	for i in actors.size():
		var a := actors[i]
		var at := a.position + Vector3(0,.86,-7.20)
		active_walls.append(box(stage,"PeerWall%02d"%(i+1),at,Vector3(4.3,1.72,.31),2,2))
	var peak_speed := PackedFloat64Array()
	var peak_torque := PackedFloat64Array()
	var first_touch := PackedInt32Array()
	var hull_peak := PackedInt32Array()
	var trace := []
	for _i in actors.size():
		peak_speed.append(0.0)
		peak_torque.append(0.0)
		first_touch.append(-1)
		hull_peak.append(0)
		trace.append([])
	for tick in range(1, 422):
		await physics_frame
		if tick in FAR_CHANGES:
			last_far = not last_far
			for a in actors:
				a.far_visual(last_far)
		for i in actors.size():
			var a := actors[i]
			var d: Dictionary = adapter.observe(a)
			var peak := float(d["forward_speed_m_s"])
			peak_speed[i] = maxf(peak_speed[i], peak)
			peak_torque[i] = maxf(peak_torque[i], absf(d["applied_total_wheel_nm"]))
			hull_peak[i] = maxi(hull_peak[i], d["hull_contacts"])
			if first_touch[i] < 0:
				for hit in a.get_colliding_bodies():
					if hit == active_walls[i]:
						first_touch[i] = tick
						break
			if tick in SAMPLE_TICKS:
				trace[i].append(kinematic(a, tick))
			var gas := .89 if tick < 260 else 0.0
			if effect == "no_motion" and i == 0:
				gas = 0.0
			var brake := 0.0 if tick < 260 else .88
			var wet := .35 if i % 2 == 1 else 0.0
			if not adapter.set_control(a,gas,brake,0,false,wet):
				ck(false, a.instance_id + " driver control rejected")
			# Explicitly exercise the same presentation synchronization even on headless.
			a.sync_visual_wheels(1.0/60.0)
	for i in actors.size():
		var a := actors[i]
		records[i]["motion"] = {
			"trace":trace[i], "peak_positive_mps":peak_speed[i],"peak_abs_applied_nm":peak_torque[i],
			"first_self_wall_contact_tick":first_touch[i],"peak_hull_contact_count":hull_peak[i],
			"final_hull_shape":native_shape_inventory(a),
		}
		var good := peak_speed[i] > 1.4 and peak_torque[i] > 50.0 and first_touch[i] > 2 and hull_peak[i] > 0
		ck(good, a.instance_id + " real input -> PT -> wheel support -> motion -> native obstacle contact")
		var all_hold_clear := true
		var positive_contact := 0
		for point: Dictionary in trace[i]:
			all_hold_clear = all_hold_clear and (point.hold == "")
			positive_contact += int(point.grounded_count > 0)
			var applied: Array = point.native_applied_slots
			var total := 0.0
			for tor in applied:
				total += tor
			ck(absf(total - float(point.output_total_torque)) < .0001, a.instance_id + " native signed slot sum equals granted powertrain/condition torque")
		ck(all_hold_clear and positive_contact >= 11, a.instance_id + " sampled native condition/drivetrain gate and stable wheel path")

func probe_shipped_main(registry: Dictionary) -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	var scene := ResourceLoader.load(path,"PackedScene") as PackedScene
	if scene == null:
		ck(false,"actual configured main stage resolves native PackedScene")
		return
	var demo := scene.instantiate() as Node3D
	if demo == null:
		ck(false,"actual configured main stage is native Node3D")
		return
	root.add_child(demo)
	for _i in range(200):
		await physics_frame
	var street: Array[Dictionary] = []
	var imported_cars: Array[Dictionary] = []
	var unallowed := []
	var scan := Array(demo.get_children())
	while not scan.is_empty():
		var node: Node = scan.pop_front()
		if node is StageVehicle:
			var car: StageVehicle = node
			var summary := native_shape_inventory(car)
			imported_cars.append({"id":car.instance_id,"model":car.model_key,"trim":car.trim_id,
				"mass":car.mass,"local_seat":vec(car.seat_marker_local()),
				"shape":summary,"position":vec(car.position),"yaw_rad":car.rotation.y,
				"support":car.observed().get("contact_count",-1)})
			continue
		if node is CollisionObject3D:
			if node is StaticBody3D:
				var ground: StaticBody3D = node
				var shapes := []
				for child in ground.get_children():
					if child is CollisionShape3D:
						var q: CollisionShape3D = child
						var shape: Shape3D = q.shape
						shapes.append({"type":shape.get_class() if shape else "null",
							"box_size_m":vec(shape.size) if shape is BoxShape3D else [],
							"disabled":q.disabled,"local_pose":pose(q.transform)})
				street.append({"mask":ground.collision_mask,"layer":ground.collision_layer,
					"surface":ground.get_meta(&"road_surface",""),"pose":pose(relative_local_transform(ground,demo)),
					"shapes":shapes})
			else:
				unallowed.append(node.get_class())
		scan.append_array(node.get_children())
	imported_cars.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.id < b.id)
	ck(imported_cars.size()==24 and street.size()==1 and unallowed.is_empty(),
		"real shipped yard has one road collider, 24 stage vehicles, no foreign colliders")
	if street.size()==1:
		var floor: Dictionary=street[0]
		ck(floor.layer==1 and floor.mask==2 and floor.surface=="dry_asphalt" and floor.shapes.size()==1
			and floor.shapes[0].type=="BoxShape3D" and absf(floor.shapes[0].box_size_m[0]-560.0)<0.000015
			and absf(floor.shapes[0].box_size_m[1]-.7)<0.000015 and absf(floor.shapes[0].box_size_m[2]-560.0)<0.000015,
			"actual shipped road collision and exact physical convention")
	for i in range(mini(imported_cars.size(),registry.instances.size())):
		var a: Dictionary = imported_cars[i]
		var r: Dictionary = registry.instances[i]
		ck(a.id==r.instance_id and a.model==r.model_key and a.trim==r.trim_id and a.support==4
			and a.shape.native_shape_count==2 and a.shape.extra_collision_objects.is_empty(),
			r.instance_id + " actual shipped stage roster/trim/shape/ground support")
	live_demo={"configured_scene":path,"one_road":street,"all_cars":imported_cars,"unexpected_world_collision_objects":unallowed}
	demo.queue_free()
	await frames(3)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--negative="):
			effect = arg.trim_prefix("--negative=")
	if effect not in ["","visual_collider","shape_edit","seat_pose","no_tire_support","no_motion"]:
		printerr("Unknown independent guard negative")
		quit(2)
		return
	var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/detached_registry.json"))
	if not registry is Dictionary or not registry.get("instances") is Array or registry.instances.size() != 24:
		printerr("missing immutable 24-row registry")
		quit(2)
		return
	await probe_shipped_main(registry)
	stage = Node3D.new()
	stage.name = "IndependentPhysicalYard"
	root.add_child(stage)
	box(stage,"ProtectedRoad",Vector3(0,-.4,25),Vector3(150,.8,180),1,2)
	adapter = Adapter.new()
	ck(adapter.prewarm(), "all candidate visual dependencies load via actual stage")
	for row: Dictionary in registry.instances:
		var b := adapter.spawn(row) as StageVehicle
		if b == null:
			ck(false, "unable to spawn actual roster " + str(row.instance_id))
			continue
		var xz: Array = row["position_xz_m"]
		b.position = Vector3(float(xz[0]), adapter.spawn_height(b)+.004, float(xz[1]))
		b.rotation.y = float(row["yaw_rad"])
		stage.add_child(b)
		actors.append(b)
		records.append({"id":row.instance_id,"model_id":row.model_key,"trim_id":row.trim_id,
			"immutable_registry_pose":pose(b.transform)})
	ck(actors.size() == 24, "all 24 exact roster rows admitted")
	if actors.size() != 24:
		emit_receipt()
		return
	await frames(100)
	negative_probe()
	await frames(16)
	for i in actors.size():
		var a := actors[i]
		a.far_visual(false)
		a.sync_visual_wheels(1.0/60.0)
		var n := static_stage(a)
		records[i]["near"] = n
		records[i]["viz_near_diagnostic"] = see_mesh(a)
		integrity(a,n,a.instance_id + " near")
	for a in actors:
		a.far_visual(true)
		a.sync_visual_wheels(1.0/60.0)
	await frames(9)
	for i in actors.size():
		var a := actors[i]
		var f := static_stage(a)
		records[i]["far"] = f
		records[i]["viz_far_diagnostic"] = see_mesh(a)
		integrity(a,f,a.instance_id + " far")
		var n: Dictionary = records[i].near
		var viz_before: Dictionary = records[i].viz_near_diagnostic
		var viz_after: Dictionary = records[i].viz_far_diagnostic
		ck(viz_before.visible_mesh_nodes > 0 and viz_after.visible_mesh_nodes > 0
			and viz_before.visible_mesh_paths != viz_after.visible_mesh_paths, a.instance_id + " native engine attached distinct loaded near and far mesh states")
		ck(n.shape == f.shape and n.seat_marker_m == f.seat_marker_m, a.instance_id + " LOD toggling cannot mutate collision topology or local seat")
	for a in actors:
		a.far_visual(false)
	await independent_block_test(actors[0])
	await execute_motion()
	emit_receipt()

func emit_receipt() -> void:
	var space := stage.get_world_3d().direct_space_state.get_class() if stage != null else ""
	ck(space == "JoltPhysicsDirectSpaceState3D" and Engine.physics_ticks_per_second == 60,
		"direct native Jolt backend at exact physical tick rate")
	var result := {
		"schema":"orom.lr130.native-physical-invariance/1", "engine":Engine.get_version_info().string,
		"native_backend":space,"physics_hz":Engine.physics_ticks_per_second,
		"gravity":ProjectSettings.get_setting("physics/3d/default_gravity"),
		"fixed_motion_checkpoints":SAMPLE_TICKS, "visual_switch_ticks":FAR_CHANGES,
		"scope":"isolated public synthetic fixture, actual native physics and loaded passive visuals; never stock, player seat authority, render fps, or device",
		"checks":checks,"faults":faults,"injected_test_only":effect,"door_negative":blocker_code,
		"door_restored":blocked_restore,"rows":records,"main_stage_live_physics":live_demo,
	}
	print("LR130_PHYSICAL_BEGIN")
	print(JSON.stringify(result,"",true,true))
	quit(0 if faults.is_empty() else 1)
