extends SceneTree
## Headless posed-geometry observation. Does not render frames or place homes.
const Wardrobe = preload("res://game/household_appearance.gd")
const Resident = preload("res://game/rural_resident.gd")
const District = preload("res://game/rural_residents.gd")
const Actor = preload("res://game/character_visual.gd")
const Rural = preload("res://game/rural_profiles.gd")
const Village = preload("res://game/village_residents.gd")
var checks := 0
var failures: Array[String] = []
var facts: Array[Dictionary] = []
var kept: Array[PackedScene] = []


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures.append(label)
		print("FAIL ", label)


func _run() -> void:
	var prior := Village.PROFILES + Rural.PEOPLE
	for member: Dictionary in prior:
		var augmented := member.duplicate(true)
		augmented.merge({"age_years":38,"life_stage":"adult","day_role":"gardening"})
		check("unchanged " + str(member.id), Wardrobe.describe(augmented).is_empty())
	var child := {"id":"family_01_n02", "age_years":7, "life_stage":"child", "day_role":"study"}
	for forbidden in [{"life_stage":"adult"}, {"age_years":6.7}, {"age_years":NAN},
			{"age_years":"7"}, {"age_years":5}, {"id":""}, {"legacy_profile":{}}, {"day_role":"mechanic"}]:
		var invalid := child.duplicate()
		invalid.merge(forbidden, true)
		check("invalid profile", Wardrobe.describe(invalid).is_empty())
	var renamed := child.duplicate()
	renamed.name = "test"
	check("stable independent of display name", Wardrobe.describe(renamed) == Wardrobe.describe(child))
	_roster()
	var signatures := {}
	for style in ["satchel","cowl","field","visor","knit"]:
		for palette in Wardrobe.COLOURS.size():
			var mesh := Wardrobe._wearable(style, palette)
			check("resource reused", mesh == Wardrobe._wearable(style, palette))
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var valid := true
			for i in range(0,indices.size(),3):
				var a := vertices[indices[i]]
				var b := vertices[indices[i+1]]
				var c := vertices[indices[i+2]]
				if not a.is_finite() or (b-a).cross(c-a).length_squared() < 1.0e-15:
					valid = false
			check(style + " triangles and one shared material", valid and indices.size() <= 400 * 3
					and mesh.get_surface_count() == 1 and mesh.surface_get_material(0) == Wardrobe._fabric)
			signatures[hash([vertices, arrays[Mesh.ARRAY_COLOR]])] = true
	for palette in Wardrobe.COLOURS.size():
		var slim := Wardrobe._wearable("satchel", palette, true)
		var data := slim.surface_get_arrays(0)
		signatures[hash([data[Mesh.ARRAY_VERTEX], data[Mesh.ARRAY_COLOR]])] = true
		check("shared material, fitted bag", slim.surface_get_material(0) == Wardrobe._fabric
				and data[Mesh.ARRAY_INDEX].size() <= 400 * 3)
	check("36 distinct fit/colour meshes", signatures.size() == 36 and Wardrobe._patterns.size() == 36)
	for i in range(1,7):
		kept.append(load(Actor.MODELS[i]))
	var incomplete := Actor.new()
	incomplete.model_index = 4
	root.add_child(incomplete)
	var broken: Skin = incomplete._meshes.front().skin.duplicate()
	broken.set_bind_name(2, "no_matching_bone")
	check("unresolved bind rejected", Wardrobe._youth_skin(incomplete.skeleton,broken,1.18) == null)
	incomplete._meshes.back().skin = null
	check("missing skin refuses partial dressing", Wardrobe.equip(incomplete,child.id,[child]) == null
			and not incomplete.skeleton.has_node(Wardrobe.NODE_NAME) and incomplete.body.scale == Vector3.ONE)
	incomplete.queue_free()
	await process_frame
	var district := District.new()
	district.save_enabled = false
	for prior_actor: Dictionary in prior:
		var legacy := _spawn(district, prior_actor, int(prior_actor.model))
		check("legacy rig " + str(prior_actor.id), not legacy.avatar.skeleton.has_node(Wardrobe.NODE_NAME)
				and is_equal_approx(legacy.avatar.target_height, 1.74)
				and legacy.avatar.model_index == prior_actor.model)
		legacy.queue_free()
		await process_frame
	for i in range(1,7):
		await _paired(district, child, i, "satchel")
	for row in [
		[15,"adolescent","study","satchel",4], [33,"adult","gardening","field",3],
		[32,"adult","transport","visor",2], [70,"elder","retired","",5],
		[38,"adult","cold_storage","knit",6], [40,"adult","teaching","cowl",1]
	]:
		var member := {"id":"p010_n01","age_years":row[0],"life_stage":row[1],"day_role":row[2]}
		await _paired(district, member, row[4], row[3])
	district.free()
	kept.clear()
	for i in 12:
		await process_frame
	print("OROM_HOUSEHOLD_APPEARANCE ",JSON.stringify({"checks":checks,"failures":failures,"pairs":facts.size()}))
	quit(0 if failures.is_empty() else 1)


func _roster() -> void:
	# Optional read-only cross-PR check. The wardrobe never loads this file at runtime.
	for path in ["res://assets/population/roster.v1.json", "res://build/roster.v1.json"]:
		if not FileAccess.file_exists(path):
			continue
		var roster: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var counts := {"styled":0,"legacy":0}
		var styles := {}
		for household: Dictionary in roster.households:
			for member: Dictionary in household.members:
				var choices := Wardrobe.describe(member)
				if member.has("legacy_profile"):
					counts.legacy += 1
					check("keep original", choices.is_empty())
				else:
					counts.styled += 1
					check("map v1 record", not choices.is_empty() and choices.stage == member.life_stage
							and choices.model in [1,2,3,4,5,6])
					styles[choices.style] = true
		print("ROSTER ",FileAccess.get_sha256(path)," ",counts," styles=",styles.keys())
		check("all styles reachable", styles.size() == 5)
		return
	print("ROSTER not supplied; standalone fixture only")


func _spawn(district: Node3D, member: Dictionary, model: int) -> CharacterBody3D:
	district.profiles = [member]
	var resident := Resident.new()
	resident.actor_id = member.id
	resident.model_index = model
	resident.ecosystem = district
	resident.visuals_enabled = true
	root.add_child(resident)
	resident.set_physics_process(false)
	return resident


func _cost(avatar: Node3D) -> Vector2i:
	var cost := Vector2i.ZERO
	for part: MeshInstance3D in avatar.body.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			cost.x += int(part.mesh.surface_get_array_index_len(surface) / 3.0)
			cost.y += 1
	return cost


# Compute true linear-blend-skinned geometry in the animated rig's coordinate
# frame. The face morph deltas are omitted; these are not screen pixels.
func _bounds(avatar: Node3D, samples: Array = []) -> AABB:
	var rig: Skeleton3D = avatar.skeleton
	var lo := Vector3.ONE * INF
	var hi := -lo
	for part: MeshInstance3D in avatar._meshes:
		var skin := part.skin
		var transforms: Array[Transform3D] = []
		for slot in skin.get_bind_count():
			var bone := Wardrobe._bone_index(rig,skin,slot)
			transforms.append(rig.get_bone_global_pose(bone) * skin.get_bind_pose(slot))
		for s in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var posed := PackedVector3Array()
			var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for i in points.size():
				var p := Vector3.ZERO
				for j in range(4 * i,4 * i + 4):
					p += (transforms[joints[j]] * points[i]) * weights[j]
				p *= avatar.body.scale
				posed.append(p)
				lo = lo.min(p)
				hi = hi.max(p)
			for sample: Dictionary in samples:
				_closest(sample, posed, arrays[Mesh.ARRAY_INDEX])
	return AABB(lo,hi-lo)


# At each strap station find the closest point on the current skinned
# triangle, not merely on the unposed AABB or a nearby bone.
func _closest(sample: Dictionary, points: PackedVector3Array, indices: PackedInt32Array) -> void:
	var p: Vector3 = sample.point
	var best: float = sample.d2
	for i in range(0,indices.size(),3):
		var a := points[indices[i]]
		var b := points[indices[i+1]]
		var c := points[indices[i+2]]
		if p.clamp(a.min(b).min(c), a.max(b).max(c)).distance_squared_to(p) > best:
			continue
		var n := (b-a).cross(c-a)
		if n.length_squared() > 1e-15 and (b-a).cross(p-a).dot(n) >= 0 \
				and (c-b).cross(p-b).dot(n) >= 0 and (a-c).cross(p-c).dot(n) >= 0:
			best = minf(best, pow((p-a).dot(n.normalized()),2))
		else:
			best = minf(best, Geometry3D.get_closest_point_to_segment(p,a,b).distance_squared_to(p))
			best = minf(best, Geometry3D.get_closest_point_to_segment(p,b,c).distance_squared_to(p))
			best = minf(best, Geometry3D.get_closest_point_to_segment(p,c,a).distance_squared_to(p))
	sample.d2 = best


func _paired(district: Node3D, member: Dictionary, model: int, expected: String) -> void:
	var before := member.duplicate(true)
	var source := Actor.new()
	source.model_index = model
	root.add_child(source)
	var plain := _bounds(source)
	var resident := _spawn(district, member, model)
	var dressed: Node3D = resident.avatar
	var choice := Wardrobe.describe(member)
	var mount := dressed.skeleton.get_node_or_null(Wardrobe.NODE_NAME) as BoneAttachment3D
	var key := "%s %s/%s" % [member.life_stage, choice.style, model]
	check(key+" attached", mount != null)
	if mount == null:
		resident.queue_free()
		source.queue_free()
		await process_frame
		return
	var item := mount.get_node("Wearable") as MeshInstance3D
	check(key+" immutable, single mount", before == member and Wardrobe.equip(dressed,member.id,[member]) == mount
			and not mount.override_pose and mount.get_child_count() == 1)
	check(key+" shape", expected.is_empty() or mount.get_meta("style") == expected)
	var extra := _cost(dressed) - _cost(source)
	check(key+" surface budget", extra.x in range(1,401) and extra.y == 1
			and item.visibility_range_end == 35.0 and item.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	await process_frame
	var samples := []
	if choice.style == "satchel":
		var band := Wardrobe._strap_path(model in [1,3,5])
		for side in [-1.0, 1.0]:
			for i in range(2,8):
				var point: Vector3 = dressed.to_local(item.to_global(band[i] * Vector3(side,1,1)))
				samples.append({"point":point, "d2":INF})
	var shape := _bounds(dressed, samples)
	var gap := 0.0
	for sample in samples:
		gap = maxf(gap, sqrt(sample.d2))
	check(key+" body height within 12 mm", absf(shape.size.y-choice.height) < .012)
	check(key+" neutral strap fit within 4 cm", gap < .040)
	var ratio := shape.size.y / plain.size.y
	check(key+" finite scaled height", shape.is_finite() and shape.size.y > 1.0 and shape.size.y < 2.05)
	if member.age_years < 18:
		check(key+" head proportion, not uniform shrink", ratio > dressed.body.scale.y + .004 and ratio < 1.0)
		for i in source._meshes.size():
			check(key+" no source skin edits", source._meshes[i].skin != dressed._meshes[i].skin)
	else:
		check(key+" adult body", is_equal_approx(ratio, dressed.body.scale.y))
	check(key+" paired source stable", _bounds(source).is_equal_approx(plain))
	var rig: Skeleton3D = dressed.skeleton
	var same := true
	var follows := true
	var start := rig.get_bone_global_pose(mount.bone_idx)
	var moved := false
	var clips := {}
	for tick in 48:
		var velocity := Vector3.ZERO
		if tick < 18:
			velocity = Vector3(0,0,1.4)
		elif tick < 29:
			velocity = Vector3(0,0,3.2)
		for actor in [source,dressed]:
			actor.update_motion(1.0/30.0,velocity,tick >= 34,false,true,.13,false)
		clips[dressed.active_clip] = true
		for bone in rig.get_bone_count():
			if not rig.get_bone_pose(bone).is_equal_approx(source.skeleton.get_bone_pose(bone)):
				same = false
		if tick % 9 == 0:
			await process_frame
			var pose := rig.get_bone_global_pose(mount.bone_idx)
			follows = follows and mount.transform.is_equal_approx(pose)
			moved = moved or not pose.is_equal_approx(start)
	check(key+" pose parity incl. walk/run/sit", same and clips.has("walk") and clips.has("run") and clips.has("sit_down_chair"))
	check(key+" bone attachment follows", follows and moved)
	var fact := {"view":key, "base_m":snappedf(plain.size.y,.001), "styled_body_m":snappedf(shape.size.y,.001),
			"base_triangles":_cost(source).x, "base_surfaces":_cost(source).y, "added_triangles":extra.x}
	if not samples.is_empty():
		fact.max_strap_distance_mm = snappedf(gap*1000.0,.1)
	facts.append(fact)
	print("PAIR ",JSON.stringify(fact))
	resident.queue_free()
	source.queue_free()
	await process_frame
