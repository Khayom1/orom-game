extends SceneTree
## A one-asset diagnostics stage. The stock bridge is optional; this is not Main.
const RIG := ["Pelvis", "Head", "Spine", "Spine1", "Spine2", "L UpperArm",
	"L Forearm", "L Hand", "L Thigh", "L Calf", "L Foot", "R UpperArm",
	"R Forearm", "R Hand", "R Thigh", "R Calf", "R Foot"]
const CLIPS := ["idle", "idle_breathe", "idle_look_around", "walk", "stroll",
	"run", "sit_down_chair", "sit_chair_idle", "stand_up_chair", "talk", "listen",
	"wave", "phone_text", "phone_talk"]
var config: Dictionary
var report := {"captures": [], "walk_deforms_skin": false, "stock": "not requested", "device": "not tested", "main_scene": "not launched"}
var world: Node3D
var model: Node3D
var rig: Skeleton3D
var player: AnimationPlayer
var bounds: AABB
var camera: Camera3D
var ambient: Environment
var key: DirectionalLight3D
var fill: DirectionalLight3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	config = JSON.parse_string(FileAccess.get_file_as_string("res://review-input.json"))
	world = Node3D.new()
	root.add_child(world)
	var packed := ResourceLoader.load(config.resource) as PackedScene
	if not packed:
		push_error("No imported PackedScene")
		quit(2)
		return
	model = packed.instantiate() as Node3D
	world.add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not rigs.is_empty():
		rig = rigs.front()
	if not players.is_empty():
		player = players.front()
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		push_error("Import has no mesh instances")
		quit(2)
		return
	var skins := 0
	var surfaces := 0
	var textured := 0
	var has_bounds := false
	for child in meshes:
		var mi := child as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		bounds = bounds.merge(box) if has_bounds else box
		has_bounds = true
		if mi.skin != null and mi.get_node_or_null(mi.skeleton) == rig:
			skins += 1
		for i in mi.mesh.get_surface_count():
			surfaces += 1
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m != null and m.albedo_texture != null:
				textured += 1
	if not has_bounds or bounds.size.y <= 0:
		push_error("No visible upright mesh")
		quit(2)
		return
	report.merge({"version": Engine.get_version_info().string,
		"display": DisplayServer.get_name(), "configured_renderer": RenderingServer.get_current_rendering_method(),
		"meshes": meshes.size(), "skinned_meshes_on_first_rig": skins,
		"surfaces": surfaces, "surfaces_with_albedo_texture": textured,
		"rigs": rigs.size(), "bones": rig.get_bone_count() if rig else 0,
		"animators": players.size(), "clips": Array(player.get_animation_list()) if player else [],
		"unposed_bounds_m": [_xyz(bounds.position), _xyz(bounds.end)]})
	var missing_bones := []
	for suffix in RIG:
		if not rig or rig.find_bone("Bip01 " + suffix) < 0:
			missing_bones.append(suffix)
	report["missing_stock_bones"] = missing_bones
	var missing := []
	for name in CLIPS:
		if not player or not player.has_animation(name):
			missing.append(name)
	report["missing_stock_clips"] = missing
	if config.capture:
		if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "mobile":
			push_error("Native capture needs the live Mobile renderer")
			quit(2)
			return
		_create_stage()
	_pose("idle", 0.0)
	await process_frame
	if config.capture:
		await _capture("front", 0, true)
		await _capture("three_quarter", 35, true)
		if not config.quick:
			await _capture("profile", -90, true)
			await _capture("full", 0, false)
			await _capture("night", 30, true, true)
			await _capture("back", 180, false)
	if rig and player and player.has_animation("walk"):
		var first := PackedVector3Array()
		var peak := 0.0
		var foot_poses := []
		var clip := player.get_animation("walk")
		for i in 8:
			_pose("walk", float(i) / 8.0)
			await process_frame
			var points := _skin_sample(meshes)
			if i == 0:
				first = points
			elif points.size() == first.size():
				for j in points.size():
					peak = maxf(peak, first[j].distance_to(points[j]))
			foot_poses.append(_feet(rig))
			if config.capture and not config.quick and i % 2 == 0:
				await _capture("walk_%d" % (i / 2), 40, false)
		report["walk_seconds"] = clip.length
		report["walk_feet_m"] = foot_poses
		report["sampled_vertices"] = first.size()
		report["sampled_peak_shift_m"] = peak
		report.walk_deforms_skin = first.size() > 0 and peak > 0.001
	if config.identity:
		await _identity_views(meshes)
	if config.stock:
		model.visible = false
		if not missing_bones.is_empty() or "idle" in missing or "walk" in missing or skins == 0:
			report.stock = "HOLD: absent expected joints, skin, idle or walk"
		else:
			await _stock_probe()
	var f := FileAccess.open(str(config.out).path_join("godot.json"), FileAccess.WRITE)
	if not f:
		push_error("Cannot write review output")
		quit(2)
		return
	f.store_string(JSON.stringify(report, "  ") + "\n")
	f.close()
	world.queue_free()
	await process_frame
	quit(2 if failed else 0)


func _pose(clip: String, fraction: float) -> void:
	if player and player.has_animation(clip):
		player.play(clip)
		player.seek(player.get_animation(clip).length * fraction, true)
		player.advance(0.0)


# CPU linear-blend sample in rig space: excludes node/root animation and morphs.
# This detects clips that move keys without moving any of the sampled skin.
func _skin_sample(meshes: Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	for child in meshes:
		var mi := child as MeshInstance3D
		if mi.skin == null or mi.get_node_or_null(mi.skeleton) != rig or not mi.is_visible_in_tree():
			continue
		var transforms: Array[Transform3D] = []
		for n in mi.skin.get_bind_count():
			var joint := mi.skin.get_bind_bone(n)
			if joint < 0:
				joint = rig.find_bone(mi.skin.get_bind_name(n))
			if joint < 0 or joint >= rig.get_bone_count():
				push_error("Unresolved bind in imported skin")
				return PackedVector3Array()
			transforms.append(rig.get_bone_global_pose(joint) * mi.skin.get_bind_pose(n))
		for surf in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(surf)
			if a[Mesh.ARRAY_WEIGHTS] == null or a[Mesh.ARRAY_BONES] == null:
				continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var stride := int(w.size() / v.size())
			for j in range(0, v.size(), maxi(1, ceili(float(v.size()) / 192.0))):
				var point := Vector3.ZERO
				for k in range(j * stride, (j + 1) * stride):
					if w[k] > 0.0:
						point += (transforms[b[k]] * v[j]) * w[k]
				points.append(point)
	return points


func _feet(skeleton: Skeleton3D) -> Dictionary:
	var result := {}
	for side in ["L", "R"]:
		var n := skeleton.find_bone("Bip01 " + side + " Foot")
		if n >= 0:
			result[side] = _xyz(skeleton.get_bone_global_pose(n).origin)
	return result


func _xyz(p: Vector3) -> Array:
	return [p.x, p.y, p.z]


# Reading both proxies together avoids calling a permanently grounded swing a pass.
func _phase_counts(samples: Array) -> Dictionary:
	var counts := {"L_only": 0, "R_only": 0, "both": 0, "none": 0}
	for pair in samples:
		var left: bool = pair.L.get("supported", false)
		var right: bool = pair.R.get("supported", false)
		if left and right:
			counts.both += 1
		elif left:
			counts.L_only += 1
		elif right:
			counts.R_only += 1
		else:
			counts.none += 1
	return counts


# Only the ground and the observer are synthetic. The resident, capsule, velocity
# update, animation, additive foot solve and contact queries use pinned game code.
class FlatSite extends Node3D:
	var player := Node3D.new()
	var lodges: Node3D
	var clock_seconds := 0.0
	var rain := 0.0
	var wind := 0.0

	func ground(_x: float, _z: float) -> float:
		return 0.0

	func home_contains(_id: String, _where: Vector3) -> bool:
		return false


func _foot_summary(samples: Array) -> Dictionary:
	var result := {}
	for side in ["L", "R"]:
		var hits := 0
		var support := 0
		var lo := INF
		var hi := -INF
		var first := Vector3.ZERO
		var span := 0.0
		var current := 0
		var best := 0
		for pair in samples:
			var reading: Dictionary = pair[side]
			if is_finite(float(reading.get("clearance", INF))):
				hits += 1
				lo = minf(lo, reading.clearance)
				hi = maxf(hi, reading.clearance)
			if reading.get("supported", false):
				support += 1
				var p: Vector3 = reading.sole
				p.y = 0.0
				if current == 0:
					first = p
				span = maxf(span, first.distance_to(p))
				current += 1
				best = maxi(current, best)
			else:
				current = 0
		result[side] = {"ray_hits": hits, "supported_ticks": support, "longest_support_ticks": best,
			"clearance_range_m": [lo, hi] if hits > 0 else [],
			"peak_xz_motion_during_support_m": span if support else null}
	return result


func _stock_probe() -> void:
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12, 0.2, 12)
	ground_shape.shape = box
	ground_shape.position.y = -0.1
	ground.add_child(ground_shape)
	world.add_child(ground)
	var site := FlatSite.new()
	world.add_child(site)
	site.add_child(site.player)
	site.player.position = Vector3(2.0, 0.0, 2.0)
	var resident := load("res://game/rural_resident.gd") as Script
	var body := resident.new() as CharacterBody3D
	body.set("ecosystem", site)
	body.set("actor_id", "review_fixture")
	body.set("model_index", 1)
	body.set("facing", PI)
	body.set("water_height", func(_x: float, _z: float) -> float: return -10.0)
	body.set("water_bed_height", site.ground)
	body.position.y = 0.005
	world.add_child(body)
	# Deliberately withhold household scheduling. Run one deterministic, short
	# dry waypoint through the real steering and movement implementation.
	body.set_physics_process(false)
	body.set("_decision_timer", 1000.0)
	var visual := body.get("avatar") as Node3D
	if not visual or not visual.get("ready_for_animation"):
		report.stock = "HOLD: resident did not initialize CharacterVisual"
		return
	var clips := []
	var frames := 0
	var idle_feet := []
	var walk_feet := []
	var start := body.position
	var speed := 0.0
	for i in 150:
		await physics_frame
		site.clock_seconds = i / 60.0
		if i == 30:
			var route: Array[Vector3] = [Vector3(0, 0, 4.8)]
			body.set("destination", route[0])
			body.set("route", route)
		body.call("_physics_process", 1.0 / 60)
		if body.is_on_floor():
			frames += 1
		if i in [29, 149]:
			clips.append(visual.get("active_clip"))
		if i >= 60 or (i >= 10 and i < 30):
			var pair := {"L": visual.call("get_foot_contact", -1.0),
				"R": visual.call("get_foot_contact", 1.0)}
			if i >= 60:
				walk_feet.append(pair)
			else:
				idle_feet.append(pair)
		speed = maxf(speed, body.velocity.z)
	var distance := body.position - start
	report.stock = {"fixture": "temporary companion slot; stock RuralResident on flat ground, no planner or Main",
		"ticks": 150, "floor_contact_ticks": frames, "clips_at_ticks_30_150": clips,
		"body_travel_m": _xyz(distance), "peak_forward_mps": speed,
		"walk_support_ticks": _phase_counts(walk_feet),
		"idle_feet_ticks_11_30": _foot_summary(idle_feet), "walk_feet_ticks_61_150": _foot_summary(walk_feet),
		"expected_states_observed": frames >= 148 and clips == ["idle", "walk"]
			and distance.z > 2.1 and distance.z < 2.34 and absf(speed - 1.17) < 0.01}


# Geometry comparison only. Stock probes instantiate a fresh, untouched model.
func _identity_views(meshes: Array) -> void:
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color("b9ada2")
	plain.roughness = 0.78
	var hidden := StandardMaterial3D.new()
	hidden.albedo_color = Color(0, 0, 0, 0)
	hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	hidden.alpha_scissor_threshold = 0.5
	var found := {}
	for child in meshes:
		var mi := child as MeshInstance3D
		for i in mi.get_surface_override_material_count():
			var material := mi.get_active_material(i)
			if not material:
				continue
			var name := material.resource_name
			if name in ["Face Neck Hands", "Hairstyle", "Brows", "Lashes"]:
				found[name] = true
				mi.set_surface_override_material(i, plain if name == "Face Neck Hands" else hidden)
	if not found.has("Face Neck Hands") or not found.has("Hairstyle"):
		push_error("Identity review needs explicit face and hair material names")
		failed = true
		return
	report["diagnostic_override_materials"] = found.keys()
	if config.capture:
		_pose("idle", 0.0)
		await _capture("identity_front", 0, true)
		await _capture("identity_three_quarter", 35, true)


func _create_stage() -> void:
	var env := WorldEnvironment.new()
	ambient = Environment.new()
	ambient.background_mode = Environment.BG_COLOR
	ambient.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = ambient
	world.add_child(env)
	key = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -30, 0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 7
	world.add_child(key)
	fill = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 45, 0)
	world.add_child(fill)
	camera = Camera3D.new()
	camera.near = 0.025
	camera.far = 40
	camera.current = true
	world.add_child(camera)
	report["adapter"] = RenderingServer.get_video_adapter_name()
	report["scale_3d"] = root.scaling_3d_scale


func _capture(label: String, yaw: float, portrait: bool, night := false) -> void:
	ambient.background_color = Color("182233" if night else "a3adb8")
	ambient.ambient_light_color = Color("8fb0eb" if night else "d0deec")
	ambient.ambient_light_energy = 0.19 if night else 0.45
	key.light_energy = 0.45 if night else 1.08
	key.light_color = Color("a8c5ff" if night else "fff3df")
	fill.light_energy = 0.22 if night else 0.34
	fill.light_color = Color("ffbb8a" if night else "dbe7fc")
	var center := bounds.get_center()
	if portrait:
		center.y = bounds.position.y + bounds.size.y * float(config.face_height)
	camera.fov = 21.24 if portrait else 28.07
	var span := bounds.size.y * (float(config.portrait_span) if portrait else 1.18)
	var distance := span / (2.0 * tan(deg_to_rad(camera.fov) / 2))
	var angle := deg_to_rad(yaw + float(config.yaw))
	camera.position = center + Vector3(sin(angle), 0, cos(angle)) * distance
	camera.look_at(center)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var name := "godot_" + label + ".png"
	if image == null or image.is_empty() or image.save_png(str(config.out).path_join(name)) != OK:
		push_error("Failed to save " + name)
		failed = true
		return
	report.captures.append({"file": name, "yaw": yaw + float(config.yaw),
		"night": night, "diagnostic_override": label.begins_with("identity_"), "size": [image.get_width(), image.get_height()]})
