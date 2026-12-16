extends SceneTree
## A quiet structural witness. Both arms use the same QA fixture and Godot
## binary. It is neither a latency benchmark nor a live save/driver test.
const BUS := "res://game/passenger_minibus.gd"
const ART := "res://game/minibus_art.gd"
const TAG := "OROM_LR070_MINIBUS_LAYOUT "
var bad: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func _hash(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK or context.update(bytes) != OK:
		bad.append("sha256_failed")
		return ""
	return context.finish().hex_encode()

func _check(ok: bool, name: String) -> void:
	if not ok: bad.append(name)

func _mat(value: Material) -> Variant:
	if value == null: return null
	var properties := {}
	for entry in value.get_property_list():
		if (int(entry.usage) & PROPERTY_USAGE_STORAGE) == 0: continue
		var name := String(entry.name)
		if name == "script": continue
		var v: Variant = value.get(name)
		if v is Resource:
			_check(not v.resource_path.is_empty(), "unexpected_unbound_material_subresource")
			v = [v.get_class(), v.resource_path, v.resource_name]
		elif typeof(v) == TYPE_OBJECT or typeof(v) == TYPE_RID or typeof(v) == TYPE_CALLABLE or typeof(v) == TYPE_SIGNAL:
			_check(false, "unexpected_material_object")
			continue
		properties[name] = v
	return [value.get_class(),properties]

func _tree(node: Node, records: Array, counts: Dictionary) -> void:
	var label := String(node.name)
	var row := {"class":node.get_class(),"name":"" if label.begins_with("@") else label,
		"children":node.get_child_count()}
	if node is Node3D:
		row.transform = node.transform
		row.visible = node.visible
	if node is CollisionObject3D:
		row.layers = [node.collision_layer,node.collision_mask]
	if node is CollisionShape3D:
		_check(node.shape is BoxShape3D,"unexpected_collision_shape")
		if node.shape is BoxShape3D:
			counts.boxes += 1
			row.box = [node.shape.size,node.disabled]
	if node is MeshInstance3D:
		_check(node.mesh != null,"empty_mesh")
		if node.mesh != null:
			var m: Mesh = node.mesh
			counts.meshes += 1
			counts.surfaces += m.get_surface_count()
			counts.triangles += floori(float(m.get_faces().size()) / 3.0)
			row.mesh = {"surfaces":[],"aabb":m.get_aabb(),"lod":[node.visibility_range_begin,
				node.visibility_range_end,node.visibility_range_begin_margin,node.visibility_range_end_margin,
				node.visibility_range_fade_mode],"shadow":node.cast_shadow,
				"material_override":_mat(node.material_override),"material_overlay":_mat(node.material_overlay)}
			for surface in m.get_surface_count():
				var arrays: Array = m.surface_get_arrays(surface)
				_check(arrays.size() == Mesh.ARRAY_MAX,"surface_channels")
				row.mesh.surfaces.append({
					"arrays_sha256":_hash(var_to_bytes(arrays)),
					"active_material":_mat(node.get_active_material(surface)),
					"primitive":(m as ArrayMesh).surface_get_primitive_type(surface) if m is ArrayMesh else -1,
					"format":(m as ArrayMesh).surface_get_format(surface) if m is ArrayMesh else -1,
					"name":(m as ArrayMesh).surface_get_name(surface) if m is ArrayMesh else ""
				})
	if node is Light3D:
		counts.lights += 1
		row.light = [node.light_color,node.light_energy,node.shadow_enabled]
		if node is SpotLight3D: row.light.append_array([node.spot_range,node.spot_angle])
		if node is OmniLight3D: row.light.append_array([node.omni_range])
	if node is AudioStreamPlayer3D:
		counts.audio += 1
		var stream: AudioStream = node.stream
		row.audio = [node.max_distance,node.volume_db,node.pitch_scale,node.bus,
			[stream.get_class(),stream.resource_path,stream.get_length()] if stream != null else []]
		if stream is AudioStreamWAV: row.audio.append(_hash(stream.data))
	records.append(row)
	for n in node.get_children(): _tree(n,records,counts)

func _snapshot(script: Script, palette_case: int) -> Dictionary:
	var van: RigidBody3D = script.new()
	var config := {"id":"fixture_only","owner":"qa","home":"qa_home"}
	if palette_case == 1: config.color = Color("d2c1a2")
	van.configure_owned(config,func(_x: float,_z: float) -> float: return 10.0)
	van.freeze = true  # Rig only: an identical immediate ready snapshot, not a driving result.
	van.audio_enabled = false
	van.position = Vector3(1.0,10.68,6.0)
	root.add_child(van)
	var counts := {"meshes":0,"triangles":0,"surfaces":0,"boxes":0,"lights":0,"audio":0}
	var tree: Array = []
	_tree(van,tree,counts)
	var doors: Array = []
	van.set_network_authority(false)
	for door: Node3D in van.doors:
		var motion: Array = []
		for fraction in [0.0,0.16,0.22,0.5,0.85,1.0]:
			door.fraction = fraction
			door._physics_process(0.0)
			motion.append([door.leaf.transform,door.collider.global_transform,door.interaction_point()])
		doors.append([door.kind,door.seat_index,door.transform,door.panel_size,door.hinge_angle,motion])
	var seats: Array = []
	for seat in 4: seats.append([van.seat_transform(seat),van.get_seat_position(seat),van.camera_transform(true,seat)])
	var wheels: Array = []
	for wheel in van.wheels: wheels.append([wheel.name,wheel.transform,wheel.get_child(0).transform])
	var same_wheel: bool = van.wheels.size() == 4 and van.wheels.all(func(w): return w.get_child(0).mesh == van.wheels[0].get_child(0).mesh)
	_check(same_wheel and doors.size() == 6 and seats.size() == 4,"rig_incomplete")
	_check(counts.meshes >= 12 and counts.triangles > 5000 and counts.triangles < 20000 and
		counts.surfaces <= 42 and counts.boxes >= 12 and counts.audio == 3 and counts.lights >= 2,"unexpected_rig_scope")
	_check(van.mass == 3180.0 and van.continuous_cd and not van.can_sleep,"body_contract")
	var effects := {}
	for id in van._effect_streams:
		var stream: AudioStream = van._effect_streams[id]
		effects[id] = [stream.resource_path,stream.get_length(),stream.get("loop")]
	var signature := {
		"tree":tree,"doors":doors,"seats":seats,"wheels":wheels,"effects":effects,
		"body":[van.mass,van.center_of_mass,van.inertia,van.continuous_cd,van.can_sleep,
			van.center_of_mass_mode,van.linear_damp,van.angular_damp,van.physics_material_override.friction,
			van.physics_material_override.bounce,van.steering_grip_frame()],
		"identity":[van.ownership_info(),van.get_meta("vehicle_kind"),van.get_meta("map_name"),van.paint_color],
	}
	van.free()
	return {"counts":counts,"digest":_hash(var_to_bytes(signature))}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var stock := args == PackedStringArray(["--stock"])
	var treatment := args == PackedStringArray(["--treatment"])
	_check(stock != treatment,"explicitly_choose_one_arm")
	_check(not ResourceLoader.has_cached(BUS) and not ResourceLoader.has_cached(ART),"already_warm")
	var script: Script = load(BUS)
	var art_cache := ResourceLoader.has_cached(ART)
	_check(art_cache == stock,"independent_art_load_did_not_match_arm")
	var palettes: Array = []
	if script == null or not script.can_instantiate():
		_check(false,"cannot_load_bus")
	else:
		palettes = [_snapshot(script,0),_snapshot(script,1)]
		_check(palettes[0].digest != palettes[1].digest,"no_palette_difference")
	print(TAG + JSON.stringify({"arm":"stock" if stock else "treatment","art_external_cached":art_cache,
		"engine":Engine.get_version_info().string,"palettes":palettes,"errors":bad}))
	quit(0 if bad.is_empty() else 1)
