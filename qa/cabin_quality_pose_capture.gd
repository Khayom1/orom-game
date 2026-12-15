extends SceneTree
## Additive observation of the real seated driver. The original six-view cabin
## gate is not edited or replaced. Actual C/A/D/Space input drives the ordinary
## camera mode, steering and brake. Only the initial player approach, morning
## clock, and two explicitly labelled observer cameras are staged.
## The stopped/proximity-validated production door hold opens the real hinge.
## No skin, vehicle surface, seat, hand target or collision is hidden/reposed.
## MovieMaker cadence is an encoding choice, never measured device performance.
const Scene = preload("res://game/main.tscn")
const Proof = preload("res://qa/cabin_quality_test.gd")
const FPS := 20
const ORIGINAL_OBSERVER_SHA := "d4aec85d1fe2deb8cff8e81c6f702fd6f35467d0094e060cf933725897aec359"
const PREFIX := "res://build/cabin-quality-pose"
const EXTRA_SOURCES := ["game/main.gd", "game/product_world.gd", "game/player.gd",
	"game/character_visual.gd", "game/resident_activity.gd", "game/rural_carry_visual.gd",
	"game/vehicle_door.gd", "game/touch_controls.gd", "game/atmosphere.gd",
	"qa/cabin_quality_capture.gd", "qa/cabin_quality_pose_capture.gd"]
var game: Node3D
var car: RigidBody3D
var observer: Camera3D
var title: Label
var caption: Label
var view := "ordinary"
var phase := "initial approach"
var frames_observed := 0
var samples: Array[Dictionary] = []
var stills: Array[Dictionary] = []
var checks: Array[Dictionary] = []
var sources: Dictionary = {}
var vehicle_visibility: Dictionary = {}
var first_drawn_frame := -1
var last_drawn_frame := -1

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, detail: Variant = null) -> bool:
	checks.append({"test": label, "passed": ok, "detail": detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))
	return ok

func hashes() -> Dictionary:
	var result: Dictionary = {}
	for path: String in Proof.SOURCES + EXTRA_SOURCES:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result

func v3(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func basis_rows(value: Basis) -> Array:
	return [v3(value.x), v3(value.y), v3(value.z)]

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func overlay() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 100
	root.add_child(canvas)
	title = Label.new()
	title.position = Vector2(20, 14)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(title)
	caption = Label.new()
	caption.position = Vector2(20, 682)
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_shadow_color", Color.BLACK)
	caption.add_theme_constant_override("shadow_offset_x", 2)
	caption.add_theme_constant_override("shadow_offset_y", 2)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(caption)

func stage(label: String, current_phase: String) -> void:
	title.text = label
	phase = current_phase
	caption.text = "Мушоҳидаи саҳнавӣ • идоракунии воқеии рул ва тормоз"

func position_observer() -> void:
	if view == "ordinary" or observer == null:
		return
	if view == "doorway":
		observer.fov = 62.0
		observer.global_position = car.global_transform * Vector3(-1.90, 1.0, 0.15)
		observer.look_at(car.global_transform * Vector3(-.49, .44, -.13), car.global_basis.y)
	else:
		# The existing authored passenger eye supplies the position. Only its
		# observation direction/FOV is staged; no production camera is changed.
		observer.fov = 50.0
		observer.global_position = car.camera_transform(true, 1).origin
		observer.look_at(car.global_transform * Vector3(-.49, .63, -.48), car.global_basis.y)
	observer.make_current()

func bone_record(rig: Skeleton3D, name: String) -> Dictionary:
	var index := rig.find_bone("Bip01 " + name)
	if index < 0:
		return {"missing": true}
	var at: Transform3D = rig.global_transform * rig.get_bone_global_pose(index)
	return {"world": v3(at.origin), "vehicle_local": v3(car.to_local(at.origin)),
		"world_basis": basis_rows(at.basis)}

func mesh_visibility() -> Dictionary:
	var result: Dictionary = {}
	for node in car.find_children("*", "MeshInstance3D", true, false):
		result[str(car.get_path_to(node))] = node.visible
	return result

func pose_sample() -> Dictionary:
	var avatar = game.player.avatar
	var rig: Skeleton3D = avatar.skeleton
	var visible_body_surfaces := 0
	for mesh: MeshInstance3D in avatar._meshes:
		if mesh.is_visible_in_tree() and mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			visible_body_surfaces += 1
	var result: Dictionary = {"frame": frames_observed, "engine_drawn_frame": Engine.get_frames_drawn(),
		"process_delta_seconds": root.get_process_delta_time(),
		"phase": phase, "view": view, "speed_mps": car.movement_speed(),
		"steering_radians": car.steering_angle, "wheel_radians": car.steering_wheel.rotation.z,
		"torso_lean_radians": avatar._drive_spine_lean, "drive_weight": avatar._drive_weight,
		"first_person": avatar._first_person, "body_visible": avatar.body.is_visible_in_tree(),
		"body_surfaces": avatar._meshes.size(), "visible_body_surfaces": visible_body_surfaces,
		"arms_visible": avatar.arms.is_visible_in_tree(), "seat": game.products.seat,
		"door_fraction": car.doors[0].fraction, "door_obstructed": car.doors[0].obstructed,
		"vehicle_origin": v3(car.global_position), "vehicle_basis": basis_rows(car.global_basis),
		"actor_origin": v3(game.player.global_position), "bones": {}, "wrists": [], "fingers": []}
	for name: String in ["Pelvis", "Spine", "Spine2", "Neck", "Head", "L Thigh", "R Thigh",
		"L Calf", "R Calf", "L Foot", "R Foot", "L UpperArm", "R UpperArm",
		"L Forearm", "R Forearm", "L Hand", "R Hand"]:
		result.bones[name] = bone_record(rig, name)
	var targets: Array[Vector3] = car.steering_hand_targets()
	for i: int in 2:
		var side: String = ["R", "L"][i]
		var hand: Dictionary = result.bones[side + " Hand"]
		var raw: Array = hand.world
		var at := Vector3(raw[0], raw[1], raw[2])
		result.wrists.append({"side": side, "target": v3(targets[i]), "error_m": at.distance_to(targets[i])})
	for i: int in rig.get_bone_count():
		var name := rig.get_bone_name(i)
		if " Finger" in name:
			var at: Transform3D = rig.global_transform * rig.get_bone_global_pose(i)
			result.fingers.append({"bone": name, "vehicle_local": v3(car.to_local(at.origin)),
				"world_basis": basis_rows(at.basis)})
	var camera := root.get_camera_3d()
	if camera != null:
		result.camera = {"origin": v3(camera.global_position), "basis": basis_rows(camera.global_basis),
			"fov": camera.fov, "near": camera.near, "staged": view != "ordinary"}
	return result

func frame() -> void:
	await process_frame
	position_observer()
	await RenderingServer.frame_post_draw
	frames_observed += 1
	last_drawn_frame = Engine.get_frames_drawn()
	if first_drawn_frame < 0:
		first_drawn_frame = last_drawn_frame
	if game != null and car != null and game.player.avatar.ready_for_animation:
		samples.append(pose_sample())

func frames(count: int) -> void:
	for i: int in count:
		await frame()

func wait_for(condition: Callable, max_frames: int) -> bool:
	for i: int in max_frames:
		await frame()
		if bool(condition.call()):
			return true
	return false

func photograph(label: String, require_full_body := false) -> void:
	await frames(3)
	var image := root.get_texture().get_image()
	var path := PREFIX + "-" + label + ".png"
	var saved := image != null and not image.is_empty() and image.save_png(path) == OK
	var pose := pose_sample()
	var camera := root.get_camera_3d()
	var visible_points: Dictionary = {}
	if require_full_body and camera != null:
		for name: String in ["Head", "Pelvis", "L Foot", "R Foot", "L Forearm", "R Forearm"]:
			var row: Array = pose.bones[name].world
			var at := Vector3(row[0], row[1], row[2])
			var pixel := camera.unproject_position(at)
			visible_points[name] = {"pixel": [pixel.x, pixel.y],
				"in_frame": not camera.is_position_behind(at) and Rect2(Vector2.ZERO, Vector2(root.size)).has_point(pixel)}
	var in_frame: bool = not visible_points.is_empty() and visible_points.values().all(func(row: Dictionary) -> bool: return row.in_frame)
	if require_full_body:
		check("full seated body landmarks are framed " + label, in_frame, visible_points)
	check("ordinary full-body pose remains active " + label, game.products.seat == 0 and not game.products.transition
		and not pose.first_person and pose.body_visible and not pose.arms_visible and pose.drive_weight > .99
		and pose.body_surfaces > 0 and pose.visible_body_surfaces == pose.body_surfaces)
	check("physical vehicle remains braked " + label, car.movement_speed() < .10, car.telemetry())
	check("original vehicle surfaces remain visible " + label, vehicle_visibility == mesh_visibility())
	check("actual image saved " + label, saved and camera != null, image.get_size() if image != null else Vector2i.ZERO)
	stills.append({"label": label, "file": path.get_file(), "sha256": FileAccess.get_sha256(path) if saved else "",
		"pose": pose, "framing": visible_points, "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"scope": "Framing/pose data are not proof of skin-surface clearance or natural palm contact; inspect the original pixels and continuous sequence."})

func turn(code: Key, label: String) -> bool:
	key(KEY_A, false)
	key(KEY_D, false)
	key(code, true)
	stage("Рул — " + ("чап" if code == KEY_A else "рост"), label)
	var reached := await wait_for(func() -> bool: return absf(car.steering_angle) > .49, FPS * 2)
	check("real steering input reaches limit " + label, reached and car.movement_speed() < .10,
		{"input": "A" if code == KEY_A else "D", "steering_radians": car.steering_angle, "speed_mps": car.movement_speed()})
	return reached

func centre() -> bool:
	key(KEY_A, false)
	key(KEY_D, false)
	stage("Рул — бозгашт ба миёна", view + " continuous return")
	var centred := await wait_for(func() -> bool: return absf(car.steering_angle) < .01, FPS * 2)
	check("released input returns physical steering " + view, centred)
	return centred

func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "mobile":
		push_error("Supplemental cabin observation requires actual Mobile rendering")
		quit(2)
		return
	# Godot consumes engine CLI options before OS.get_cmdline_args(). The
	# external receipt binds the exact command, native MovieMaker banner,
	# decoded AVI rate/frame count and these actual sampled frame deltas.
	if Engine.get_write_movie_path().is_empty():
		push_error("Continuous cabin observation requires native MovieMaker")
		quit(2)
		return
	if FileAccess.file_exists(PREFIX + ".json"):
		push_error("Preserve the previous cabin pose report before a new run")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute("res://build")
	sources = hashes()
	if not check("original six-view observer stays unchanged", FileAccess.get_sha256("res://qa/cabin_quality_capture.gd") == ORIGINAL_OBSERVER_SHA):
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.frame_sampling_active = false
	game.settings.adaptive = false
	game.settings.quality = 1
	game.settings.fps = 0
	game._apply_settings()
	game.controls.hud_visible = false
	car = game.products.fleet[0]
	vehicle_visibility = mesh_visibility()
	game.climate.elapsed_seconds = (9.0 - game.Climate.START_HOUR) * 60.0
	game._update_climate(0.0)
	overlay()
	stage("Пеш аз нишастан — наздикшавии саҳнавӣ", "disclosed player approach")
	await frames(FPS * 3)
	var point: Vector3 = car.global_transform * Vector3(-1.7, 0, .1)
	point.y = game._shore_height(point.x, point.z) + .04
	game.player.global_position = point
	game.player.reset_motion()
	game.player.first_person = true
	await frames(5)
	var direction: Vector3 = car.doors[0].interaction_point() - game.player.camera.global_position
	game.player.yaw = atan2(-direction.x, -direction.z)
	game.player.pitch = clampf(asin(direction.normalized().y), -1.18, .68)
	await frames(5)
	game.interaction.refresh_context()
	if not check("real door is the selected ordinary entry context", game.interaction.target == car.doors[0]
		and game.interaction.action == &"vehicle_enter"):
		await finish()
		return
	game.interaction.capture_context_target()
	game.products.handle_action(&"vehicle_enter")
	var seated := await wait_for(func() -> bool: return game.products.seat == 0 and not game.products.transition and game.player.avatar.action_name.is_empty(), FPS * 4)
	if not check("real entry finishes at the original seat", seated and car.engine_running):
		await finish()
		return
	key(KEY_SPACE, true)
	# Select the ordinary cabin and exterior modes through actual camera input.
	key(KEY_C, true)
	await frame()
	key(KEY_C, false)
	await frames(5)
	check("ordinary camera input selects original cabin mode", game.products.interior and game.player.avatar._first_person)
	key(KEY_C, true)
	await frame()
	key(KEY_C, false)
	await frames(6)
	if not check("ordinary camera input restores full-body mode", not game.products.interior and not game.player.avatar._first_person):
		await finish()
		return
	stage("Камераи оддии шахси сеюм", "ordinary third-person")
	await photograph("ordinary-third-person")
	var closed := await wait_for(func() -> bool: return car.doors[0].fraction < .01 and not car.doors[0].is_open, FPS * 2)
	check("automatic entry door finishes its original close", closed)
	var before_fraction: float = car.doors[0].fraction
	var handle_distance: float = game.player.global_position.distance_to(car.doors[0].interaction_point())
	# Inside-seat door access is disclosed observation staging through the same
	# public handler used by a contextual hold; its speed/range/hinge collision
	# validation remains active. There is no direct fraction or collider write.
	var opened: bool = car.doors[0].hold_use(game.player)
	var door_ready := await wait_for(func() -> bool: return car.doors[0].fraction > .99 and not car.doors[0].obstructed and game.player.avatar.action_name.is_empty(), FPS * 3)
	if not check("validated real door hold completes actual hinge and gesture", opened and before_fraction < .01
		and handle_distance <= 3.1 and door_ready, {"before": before_fraction, "after": car.doors[0].fraction,
		"handle_distance_m": handle_distance, "obstructed": car.doors[0].obstructed}):
		await finish()
		return
	observer = Camera3D.new()
	observer.name = "DisclosedCabinPoseObserver"
	observer.near = .035
	observer.far = 640.0
	game.add_child(observer)
	view = "doorway"
	stage("Нигоҳи саҳнавӣ аз дар — тан, курсӣ ва пойҳо", "doorway neutral")
	await photograph("door-neutral", true)
	if not await turn(KEY_A, "doorway left limit"):
		await finish()
		return
	await photograph("door-left", true)
	if not await centre():
		await finish()
		return
	if not await turn(KEY_D, "doorway right limit"):
		await finish()
		return
	await photograph("door-right", true)
	if not await centre():
		await finish()
		return
	view = "passenger"
	stage("Нигоҳи саҳнавӣ аз курсии мусофир — дастҳо", "passenger neutral")
	await photograph("passenger-neutral")
	if not await turn(KEY_A, "passenger left limit"):
		await finish()
		return
	await photograph("passenger-left")
	if not await centre():
		await finish()
		return
	if not await turn(KEY_D, "passenger right limit"):
		await finish()
		return
	await photograph("passenger-right")
	await centre()
	await finish()

func finish() -> void:
	key(KEY_A, false)
	key(KEY_D, false)
	key(KEY_W, false)
	key(KEY_C, false)
	key(KEY_SPACE, false)
	game.controls.reset_input()
	view = "ordinary"
	game.products.car_camera.make_current()
	var audio: Node = game.soundscape
	var retiring: int = audio.shutdown()
	var started := Time.get_ticks_msec()
	while not audio.playbacks_retired() and Time.get_ticks_msec() - started < 1000:
		await frame()
	check("existing ambient playbacks retire before teardown", audio.playbacks_retired(),
		{"playbacks": retiring, "elapsed_ms": Time.get_ticks_msec() - started})
	check("all original model and observed source bytes stay unchanged", sources == hashes())
	var ok: bool = checks.all(func(row: Dictionary) -> bool: return row.passed)
	var report := {"passed": ok, "visual_acceptance": null, "visual_review_required": true,
		"checks": checks, "stills": stills, "samples": samples, "source_before": sources,
		"source_after": hashes(), "source_stable": sources == hashes(),
		"frames_observed": frames_observed, "first_engine_drawn_frame": first_drawn_frame,
		"last_engine_drawn_frame": last_drawn_frame, "encoding_fps": FPS,
		"native_movie_path": Engine.get_write_movie_path(), "engine_arguments": OS.get_cmdline_args(),
		"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(),
		"display_server": DisplayServer.get_name(), "adapter": RenderingServer.get_video_adapter_name(),
		"vehicle_surface_visibility_unchanged": vehicle_visibility == mesh_visibility(),
		"scope": "Additive original-main visual observation; original six-view gate unchanged. One staged player approach/morning clock; real C/A/D/Space inputs; disclosed stopped/range-validated door hold; doorway/passenger observer cameras staged. Full skin and all car meshes retained. Bone/wrist records do not certify natural palm contact or skin clearance. MovieMaker cadence is not measured FPS. Inspection-mode audio is not acoustic evidence."}
	FileAccess.open(PREFIX + ".json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	game.queue_free()
	await process_frame
	await process_frame
	await process_frame
	print("OROM_CABIN_POSE_CAPTURE_" + ("OK" if ok else "FAILED"))
	quit(0 if ok else 1)
