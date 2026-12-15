extends "res://qa/cabin_quality_pose_capture.gd"
## Preserve the complete published seven-view/input sequence, then append six
## disclosed close cameras. The original observer and its teardown are called,
## not replaced. Actual weighted skin is evaluated only after real drawn stills.
const SurfaceObserver = preload("res://qa/steering_grip_surface_observer.gd")
const HandSkin = preload("res://qa/hand_skin.gd")
const INHERITED_OBSERVER_SHA := "ab1e67e045a67a56545e0e97987d7d5a5092886255978fc386b1e49ad04393b4"
const NATIVE_ORACLE_SHA := "78e92866ca0b6d687452074f46465f60417128ccecb9b8f186b97978fc94742e"
const CLOSE_PREFIX := "res://build/steering-grip-close"
const ORIGINAL_LABELS := ["ordinary-third-person", "door-neutral", "door-left", "door-right", "passenger-neutral", "passenger-left", "passenger-right"]
const SOURCES := ["qa/steering_grip_quality_capture.gd", "qa/steering_grip_surface_observer.gd", "qa/steering_grip_quality_test.gd", "qa/hand_skin.gd", "qa/cabin_quality_pose_capture.gd", "game/rural_driver.gd", "assets/vehicles/sarband_4x4.glb", "assets/rural_vehicle/rural_pickup.glb", "assets/vehicles/instruments/rim_patch.json"]
var surface_observer: SurfaceObserver
var skin_points: Dictionary = {}
var finished_original_phase := false
var finishing := false
var prefix_report: Dictionary = {}
var rim_geometry: Dictionary = {}

func hashes() -> Dictionary:
	var result := super.hashes()
	for path: String in SOURCES:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func _run() -> void:
	if FileAccess.file_exists(CLOSE_PREFIX + ".json") or FileAccess.file_exists(CLOSE_PREFIX + "-original-seven.json"):
		push_error("Preserve the previous steering close-up evidence before running")
		quit(2)
		return
	if not check("published seven-view observer and native surface oracle are unchanged",
		FileAccess.get_sha256("res://qa/cabin_quality_pose_capture.gd") == INHERITED_OBSERVER_SHA
		and FileAccess.get_sha256("res://qa/steering_grip_quality_test.gd") == NATIVE_ORACLE_SHA):
		quit(2)
		return
	await super._run()

func position_observer() -> void:
	if (view == "close-door" or view == "close-passenger") and observer != null:
		# These are additional labelled observers, not production-camera edits.
		# The near-side eye stays outside the full driver's head/torso. The
		# passenger-side eye is across the console. All cabin/skin meshes remain.
		observer.fov = 44.0
		var local_eye := Vector3(-1.30, .85, -.15) if view == "close-door" else Vector3(.22, .85, -.18)
		observer.global_position = car.global_transform * local_eye
		observer.look_at(car.steering_wheel.global_position, car.global_basis.y)
		observer.make_current()
	else:
		super.position_observer()

func prepare_surface_observer() -> bool:
	if surface_observer != null:
		return true
	surface_observer = SurfaceObserver.new()
	var ready: bool = surface_observer.rim_mesh(car)
	if not check("current imported rim has actual closed triangle geometry", ready,
		{"triangles": surface_observer.triangles.size()}):
		surface_observer = null
		return false
	for side: String in ["R", "L"]:
		skin_points[side] = HandSkin.points(game.player.avatar, side)
	var mesh := car.steering_wheel as MeshInstance3D
	var surfaces: Array[Dictionary] = []
	for surface: int in mesh.mesh.get_surface_count():
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var points: Array = []
		var directions: Array = []
		for point: Vector3 in positions: points.append(v3(point))
		for normal: Vector3 in normals: directions.append(v3(normal))
		var material := mesh.mesh.surface_get_material(surface)
		surfaces.append({"surface": surface, "material": material.resource_name if material != null else "",
			"vertices": points, "normals": directions, "indices": Array(indices)})
	rim_geometry = {"mesh_path": str(game.get_path_to(mesh)), "surfaces": surfaces,
		"asset_sha256": FileAccess.get_sha256("res://assets/vehicles/sarband_4x4.glb"),
		"scope": "Actual unchanged imported geometry arrays, not a torus substitute."}
	return true

func photograph(label: String, require_full_body := false) -> void:
	await super.photograph(label, require_full_body)
	if stills.is_empty() or not prepare_surface_observer():
		return
	var avatar: Node3D = game.player.avatar
	var contacts: Array[Dictionary] = []
	for side: String in ["R", "L"]:
		var metric: Dictionary = surface_observer.contact_metrics(avatar, car, side, skin_points[side])
		metric["side"] = side
		contacts.append(metric)
		var tag := label + " " + side
		check("surface three-ray agreement " + tag, metric.membership_ambiguous == 0, metric.membership_ambiguous)
		check("surface actual skin avoids rim penetration " + tag, metric.vertices > 100 and metric.inside_2mm == 0,
			{"vertices": metric.vertices, "inside_2mm": metric.inside_2mm, "maximum_m": metric.maximum_penetration_m})
		check("surface palmar skin has supported contact " + tag, metric.palm_vertices >= 3 and metric.palm_near_6mm >= 3 and metric.palm_minimum_m < .004,
			{"palmar_vertices": metric.palm_vertices, "near": metric.palm_near_6mm, "minimum_m": metric.palm_minimum_m})
		check("surface palmar normal faces actual rim " + tag, metric.palm_opposition > .5, metric.palm_opposition)
		var digits_ok: bool = metric.digits.size() == 5
		var wraps: bool = digits_ok
		for digit: String in metric.digits:
			digits_ok = digits_ok and float(metric.digits[digit].distance_m) < .008
			var point: Array = metric.digits[digit].rim
			wraps = wraps and (float(point[2]) > .005 if digit == "0" else float(point[2]) < -.005)
		check("surface all five digits contact actual rim " + tag, digits_ok, metric.digits)
		check("surface thumb and four fingers oppose " + tag, wraps, metric.digits)
		var length_error: float = surface_observer.finger_lengths(avatar, side)
		check("surface original phalanx lengths retained " + tag, length_error < .0001, length_error)
	stills[-1]["surface_contact"] = contacts
	stills[-1]["wheel_transform"] = {"origin": v3(car.steering_wheel.global_position), "basis": basis_rows(car.steering_wheel.global_basis)}
	if view.begins_with("close-"):
		var camera := root.get_camera_3d()
		var framed := camera != null
		var pixels: Array[Dictionary] = []
		for side: String in ["R", "L"]:
			for vertex: Dictionary in skin_points[side]:
				var world: Vector3 = HandSkin.world_point(avatar.skeleton, vertex)
				var pixel := camera.unproject_position(world) if camera != null else Vector2(-1, -1)
				var inside: bool = camera != null and not camera.is_position_behind(world) and Rect2(Vector2(3, 3), Vector2(root.size) - Vector2(6, 6)).has_point(pixel)
				framed = framed and inside
				pixels.append({"side": side, "label": vertex.label, "pixel": [pixel.x, pixel.y], "in_frame": inside})
		check("close camera frames both actual weighted hands " + label, framed, {"vertices": pixels.size()})
		stills[-1]["actual_skin_framing"] = pixels

func write_phase_report(path: String, report: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))

func finish() -> void:
	if finishing:
		return
	finishing = true
	var labels: Array = []
	for still: Dictionary in stills: labels.append(still.label)
	var original_ok: bool = checks.all(func(row: Dictionary) -> bool: return row.passed)
	finished_original_phase = labels == ORIGINAL_LABELS and original_ok and absf(car.steering_angle) < .01
	check("all original seven views and real final steering return complete before added views", finished_original_phase,
		{"labels": labels, "steering_radians": car.steering_angle})
	prefix_report = {"phase": "original-seven-before-added-closeups", "teardown_not_yet_run": true,
		"passed_so_far": finished_original_phase, "source_before": sources, "source_after": hashes(),
		"source_stable": sources == hashes(), "checks": checks.duplicate(true), "stills": stills.duplicate(true),
		"samples": samples.duplicate(true), "frames_observed": frames_observed,
		"scope": "Original published sequence and all accumulated checks retained; final cleanup/result remain in cabin-quality-pose.json."}
	write_phase_report(CLOSE_PREFIX + "-original-seven.json", prefix_report)
	if finished_original_phase:
		for side_view: String in ["close-door", "close-passenger"]:
			view = side_view
			stage("Нигоҳи наздики рул — " + ("аз дар" if side_view == "close-door" else "аз мусофир"), side_view + " neutral")
			if not await centre(): break
			await photograph(side_view + "-neutral")
			if not await turn(KEY_A, side_view + " left limit"): break
			await photograph(side_view + "-left")
			if not await centre(): break
			if not await turn(KEY_D, side_view + " right limit"): break
			await photograph(side_view + "-right")
			if not await centre(): break
	check("thirteen original and added views are present", stills.size() == 13, stills.size())
	var added: Array[Dictionary] = []
	for still: Dictionary in stills:
		if str(still.label).begins_with("close-"): added.append(still)
	write_phase_report(CLOSE_PREFIX + ".json", {"phase": "before-original-teardown", "teardown_not_yet_run": true,
		"overall_result_in": "cabin-quality-pose.json", "passed_so_far": checks.all(func(row: Dictionary) -> bool: return row.passed),
		"visual_acceptance": null, "original_seven_complete": finished_original_phase, "checks": checks,
		"stills": added, "rim_geometry": rim_geometry, "source_before": sources, "source_after": hashes(),
		"source_stable": sources == hashes(), "frames_observed": frames_observed,
		"scope": "Read-only actual skin/triangle and staged-camera observations. Final result requires the unchanged inherited teardown and its clean native log; no natural-hand art or measured FPS claim."})
	# This retains the original input release, real audio retirement assertion,
	# source check, full final report, three-frame cleanup and final exit marker.
	await super.finish()
