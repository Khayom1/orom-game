extends SceneTree
## Real GodotPhysics3D colliders; no rendered mesh or game integration.

const AGES := ["child", "adolescent", "elder"]
const FRAMES := 145
const FPS := 60.0
const EPS := 0.0025
const FLOOR_LAYER := 1
const NPC_LAYER := 2
const STAND_LANE := ["always_near", "near_far_near"]
const ORIGIN_Z := -1.25

class Bench extends Node3D:
	var assertions := 0
	var failures := PackedStringArray()
	var result := {}
	var lanes := {}
	var profiles: Dictionary
	var library := AnimationLibrary.new()
	var log_dir := ""
	var tracker_frame := 0
	var shape_cache := {}
	var negative_support_track := false
	var fake_pose_motion := false

	func check(condition: bool, label: String) -> void:
		assertions += 1
		if not condition:
			failures.append(label)

	func converted(raw: Array) -> Vector3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))

	func packed_i16_m(file: FileAccess) -> float:
		var raw := file.get_16()
		return float(raw - 65536 if raw >= 32768 else raw) / 10_000.0

	func packed_xyz_m(file: FileAccess) -> Array:
		return [packed_i16_m(file),packed_i16_m(file),packed_i16_m(file)]

	func read_binary_profiles() -> Dictionary:
		var file := FileAccess.open("res://age-anchors.bin",FileAccess.READ)
		if file == null or file.get_length() != 221:
			return {}
		if file.get_buffer(4).get_string_from_ascii() != "ORE1" or file.get_8() != AGES.size():
			return {}
		var age_data := {}
		for age in AGES:
			var profile := {"height_m":packed_i16_m(file),"capsule_radius_m":packed_i16_m(file),
				"capsule_center_z_m":packed_i16_m(file),"crown_sample_midpoint_m":packed_xyz_m(file),"sides":{}}
			for side in ["L","R"]:
				profile["sides"][side] = {"sole":{"anchor_m":packed_xyz_m(file)},
					"hand":{"outer_contour_m":packed_xyz_m(file)}, "landmarks":{}}
				for limb in ["shoulder","hip","knee"]:
					profile["sides"][side]["landmarks"][limb] = {"center_m":packed_xyz_m(file)}
			age_data[age] = profile
		return age_data

	func close_quantized(a: Variant, b: Variant) -> bool:
		if a is Array and b is Array:
			if a.size() != b.size():
				return false
			for i in range(a.size()):
				if not close_quantized(a[i],b[i]):
					return false
			return true
		if a is Dictionary and b is Dictionary:
			for key in a:
				if not b.has(key) or not close_quantized(a[key],b[key]):
					return false
			return true
		return absf(float(a)-float(b)) <= 0.0000501

	func profile_valid(profile: Dictionary) -> bool:
		var height := float(profile["height_m"])
		var radius := float(profile["capsule_radius_m"])
		var axis_z := float(profile["capsule_center_z_m"])
		return is_finite(height) and is_finite(radius) and is_finite(axis_z) and radius > 0.0 and height > 2.0*radius

	func prepare_clip() -> void:
		var clip := Animation.new()
		clip.resource_scene_unique_id = "Animation_pose1"
		clip.length = 1.0
		clip.loop_mode = Animation.LOOP_LINEAR
		var tracks := [["Chest", Vector3.FORWARD, 0.045], ["Shoulder_L", Vector3.RIGHT, 0.12], ["Shoulder_R", Vector3.RIGHT, -0.09]]
		if negative_support_track:
			tracks.append(["Knee_R",Vector3.RIGHT,.16])
		for item in tracks:
			var track := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(track, NodePath("Skeleton:" + item[0]))
			var angle: float = item[2]
			var axis: Vector3 = item[1]
			for point in [[0.0, 0.0], [0.25, angle], [0.75, -angle], [1.0, 0.0]]:
				clip.rotation_track_insert_key(track, point[0], Quaternion(axis, point[1]))
		var base := log_dir.path_join("shared-motion.res")
		check(ResourceSaver.save(clip, base) == OK, "save one shared native clip")
		var shared := ResourceLoader.load(base) as Animation
		if shared == null:
			check(false, "native clip reopens")
			return
		check(shared.get_track_count() == (4 if negative_support_track else 3), "native clip track count")
		for index in range(3):
			check(ResourceSaver.save(clip, log_dir.path_join("duplicate%d.res" % index)) == OK, "serialize native duplicate %d" % index)
		check(library.add_animation("idle", shared) == OK, "attach one clip to animation library")

	func box(position_m: Vector3, size_m: Vector3, label: String) -> StaticBody3D:
		var body := StaticBody3D.new()
		body.name = label
		body.position = position_m
		body.collision_layer = FLOOR_LAYER
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = size_m
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		add_child(body)
		return body

	func bone(skeleton: Skeleton3D, id: String, parent_name: String, pos_m: Vector3, all_bones: Dictionary) -> void:
		var index := skeleton.get_bone_count()
		skeleton.add_bone(id)
		var parent_pos_m := Vector3.ZERO
		if not parent_name.is_empty():
			var parent_idx := skeleton.find_bone(parent_name)
			skeleton.set_bone_parent(index, parent_idx)
			parent_pos_m = all_bones[parent_name]
		var local_m := pos_m-parent_pos_m
		skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, local_m))
		skeleton.set_bone_pose_position(index, local_m)
		all_bones[id] = pos_m

	func npc(x_m: float, z_m: float, profile: Dictionary) -> Dictionary:
		var radius := float(profile["capsule_radius_m"])
		var height := float(profile["height_m"])
		var center_z := float(profile["capsule_center_z_m"])
		var candidate := CharacterBody3D.new()
		candidate.collision_layer = NPC_LAYER
		candidate.collision_mask = FLOOR_LAYER
		candidate.safe_margin = .001
		candidate.floor_snap_length = .10
		candidate.position = Vector3(x_m,.05,z_m)
		var key := Vector2(radius,height)
		if not shape_cache.has(key):
			var new_shape := CapsuleShape3D.new()
			new_shape.height = height
			new_shape.radius = radius
			shape_cache[key] = new_shape
		var capsule: CapsuleShape3D = shape_cache[key]
		var collider := CollisionShape3D.new()
		collider.name = "StableBodyEnvelope"
		collider.position = Vector3(0,height/2.0,center_z)
		collider.shape = capsule
		candidate.add_child(collider)
		var info := {"body":candidate, "collider":collider,"original_shape":capsule}
		add_child(candidate)
		return info

	func rig(info: Dictionary, profile: Dictionary) -> void:
		var avatar: CharacterBody3D = info["body"]
		var skeleton := Skeleton3D.new()
		skeleton.name = "Skeleton"
		avatar.add_child(skeleton)
		var all_bones := {}
		var left: Dictionary = profile["sides"]["L"]
		var right: Dictionary = profile["sides"]["R"]
		var pelvis := (converted(left["landmarks"]["hip"]["center_m"])+converted(right["landmarks"]["hip"]["center_m"]))/2.0
		var clavicle_left := converted(left["landmarks"]["shoulder"]["center_m"])
		var clavicle_right := converted(right["landmarks"]["shoulder"]["center_m"])
		var chest := (clavicle_left+clavicle_right)/2.0
		var head := converted(profile["crown_sample_midpoint_m"])
		head.y -= .07*float(profile["height_m"])
		bone(skeleton,"Pelvis","",pelvis,all_bones)
		bone(skeleton,"Chest","Pelvis",chest,all_bones)
		bone(skeleton,"Head","Chest",head,all_bones)
		for hand in ["L","R"]:
			var side: Dictionary = profile["sides"][hand]
			bone(skeleton,"Shoulder_"+hand,"Chest",converted(side["landmarks"]["shoulder"]["center_m"]),all_bones)
			bone(skeleton,"Hand_"+hand,"Shoulder_"+hand,converted(side["hand"]["outer_contour_m"]),all_bones)
			bone(skeleton,"Hip_"+hand,"Pelvis",converted(side["landmarks"]["hip"]["center_m"]),all_bones)
			bone(skeleton,"Knee_"+hand,"Hip_"+hand,converted(side["landmarks"]["knee"]["center_m"]),all_bones)
			bone(skeleton,"Sole_"+hand,"Knee_"+hand,converted(side["sole"]["anchor_m"]),all_bones)
		var animation := AnimationPlayer.new()
		avatar.add_child(animation)
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animation.add_animation_library("",library)
		animation.play("idle")
		info["skeleton"] = skeleton
		info["animation"] = animation
		info["last_sample_seconds"] = -1.0
		info["sample_calls"] = 0
		info["first_pose"] = Vector3.ZERO
		info["peak_pose_movement_m"] = 0.0
		info["max_foot_error_m"] = 0.0
		info["max_ground_sole_error_m"] = 0.0

	func door(x_m: float, width_m: float, lintel: float) -> void:
		for sign_x in [-1,1]:
			box(Vector3(x_m+float(sign_x)*(width_m/2.0+.20),.99,0),Vector3(.40,2.0,.60),"Jamb")
		box(Vector3(x_m,lintel+.25,0),Vector3(width_m,.50,.60),"Lintel")

	func init_case(age: String, label: String, index: int, profile: Dictionary, width_m: float, lintel_m: float) -> void:
		var x := 3.0*index
		box(Vector3(x,-.10,0),Vector3(2.36,.20,8),"Floor")
		var stand := label in STAND_LANE
		var info := npc(x, 0.0 if stand else ORIGIN_Z, profile)
		info["lane_x"] = x
		info["touched"] = false
		info["door_width_m"] = width_m
		info["door_lintel_m"] = lintel_m
		info["grounded_frames_after_settle"] = 0
		if stand:
			rig(info, profile)
		else:
			door(x,width_m,lintel_m)
		lanes[age][label] = info

	func _ready() -> void:
		log_dir = OS.get_cmdline_user_args()[0]
		var args := OS.get_cmdline_user_args()
		negative_support_track = args.size() == 2 and args[1] == "bad-support"
		fake_pose_motion = args.size() == 2 and args[1] == "fake-motion"
		profiles = read_binary_profiles()
		if profiles.is_empty():
			printerr("AGE_ENVELOPE bad compact descriptor size, magic or count")
			set_physics_process(false)
			get_tree().quit(2)
			return
		var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://profiles.json"))["ages"]
		var version := Engine.get_version_info()
		check(version["major"] == 4 and version["minor"] == 6 and version["patch"] == 3 and version["status"] == "stable" and version["hash"].begins_with("7d41c59c4"), "exact Godot 4.6.3 official runtime")
		prepare_clip()
		var index := 0
		var low_height := (float(profiles["child"]["height_m"])+float(profiles["adolescent"]["height_m"]))/2.0
		for age in AGES:
			var profile: Dictionary = profiles[age]
			check(profile_valid(profile), age+" valid capsule domain")
			check(close_quantized(profile,source[age]), age+" every compact field agrees within 0.05mm")
			check(converted(profile["sides"]["L"]["sole"]["anchor_m"]).x > 0 and converted(profile["sides"]["R"]["sole"]["anchor_m"]).x < 0,age+" packed handed side order")
			var malformed := profile.duplicate()
			malformed["capsule_radius_m"] = -0.03
			check(not profile_valid(malformed), age+" rejects negative radius")
			malformed["capsule_radius_m"] = profile["height_m"]
			check(not profile_valid(malformed), age+" rejects height below diameter")
			malformed["capsule_radius_m"] = INF
			check(not profile_valid(malformed), age+" rejects nonfinite radius")
			var radius := float(profile["capsule_radius_m"])
			var center_z := float(profile["capsule_center_z_m"])
			for hand in ["L","R"]:
				var sole := converted(profile["sides"][hand]["sole"]["anchor_m"])
				var outer := converted(profile["sides"][hand]["hand"]["outer_contour_m"])
				var sign_x := 1 if hand == "L" else -1
				check(sign_x*sole.x > 0.0 and sign_x*outer.x > 0.0, age+" native handed "+hand)
				check(Vector2(sole.x,sole.z-center_z).length() <= radius, age+" sole anchor within plan view "+hand)
			lanes[age] = {}
			for label in STAND_LANE:
				init_case(age,label,index,profile,0.0,0.0)
				index += 1
			init_case(age,"clear",index,profile,2.0*radius+.13,2.0)
			index += 1
			init_case(age,"narrow",index,profile,2.0*radius-.06,2.0)
			index += 1
			init_case(age,"short_lintel",index,profile,.77,low_height)
			index += 1
		lanes["unsupported"] = npc(-8.0,0.0,profiles["child"])
		set_physics_process(true)

	func contact_position(info: Dictionary, id: String) -> Vector3:
		var skeleton: Skeleton3D = info["skeleton"]
		return skeleton.get_bone_global_pose(skeleton.find_bone(id)).origin

	func sample_stance(age: String, label: String, profile: Dictionary, info: Dictionary) -> void:
		var dropout := label == "near_far_near" and tracker_frame >= 51 and tracker_frame < 105
		var time_s := fposmod(float(tracker_frame)/FPS,1.0)
		var anim: AnimationPlayer = info["animation"]
		var skeleton: Skeleton3D = info["skeleton"]
		var body: CharacterBody3D = info["body"]
		var collider: CollisionShape3D = info["collider"]
		if not dropout:
			anim.seek(0.0 if fake_pose_motion else time_s,true,true)
			skeleton.force_update_all_bone_transforms()
			info["last_sample_seconds"] = time_s
			info["sample_calls"] += 1
		if tracker_frame == 1:
			info["first_pose"] = contact_position(info,"Hand_L")
		info["peak_pose_movement_m"] = maxf(info["peak_pose_movement_m"],contact_position(info,"Hand_L").distance_to(info["first_pose"]))
		if tracker_frame <= 30:
			return
		var radius := float(profile["capsule_radius_m"])
		var height := float(profile["height_m"])
		var shape := collider.shape as CapsuleShape3D
		check(shape == info["original_shape"] and is_equal_approx(shape.radius,radius) and
			is_equal_approx(shape.height,height) and is_equal_approx(collider.position.y,height/2.0) and
			is_equal_approx(collider.position.z,float(profile["capsule_center_z_m"])) and collider.position.x == 0,
			age+"/"+label+" stable capsule identity, dimensions and local offset "+str(tracker_frame))
		check(body.is_on_floor() and absf(body.position.y) < EPS, age+"/"+label+" stable engine contact "+str(tracker_frame))
		for hand in ["L","R"]:
			var contact := contact_position(info,"Sole_"+hand)
			var sole := converted(profile["sides"][hand]["sole"]["anchor_m"])
			var error := contact.distance_to(sole)
			var ground_error := absf((body.position+contact).y)
			info["max_foot_error_m"] = maxf(info["max_foot_error_m"],error)
			info["max_ground_sole_error_m"] = maxf(info["max_ground_sole_error_m"],ground_error)
			check(error < 0.00005 and ground_error < EPS, age+"/"+label+" fixed "+hand+" sole at "+str(tracker_frame))

	func drive(info: Dictionary, delta: float, forward: bool) -> void:
		var body: CharacterBody3D = info["body"]
		body.velocity = Vector3(0,body.velocity.y - 9.81*delta,1.65 if forward else 0)
		body.move_and_slide()
		if tracker_frame > 30 and body.is_on_floor():
			info["grounded_frames_after_settle"] += 1
		for index in range(body.get_slide_collision_count()):
			var item := body.get_slide_collision(index)
			var other := item.get_collider() as Node
			if other != null and not is_zero_approx(item.get_normal().z) and absf(item.get_normal().y) < .80:
				info["touched"] = true

	func report() -> void:
		for age in AGES:
			result[age] = {"stance":{}, "doors":{}}
			var data: Dictionary = lanes[age]
			var profile: Dictionary = profiles[age]
			check(data["always_near"]["original_shape"] == data["near_far_near"]["original_shape"] and
				data["always_near"]["original_shape"] == data["clear"]["original_shape"],
				age+" same immutable capsule resource by age")
			for label in STAND_LANE:
				var row: Dictionary = data[label]
				var future_samples := FRAMES if label == "always_near" else FRAMES-54
				var anim: AnimationPlayer = row["animation"]
				var s: Skeleton3D = row["skeleton"]
				check(row["sample_calls"] == future_samples, age+"/"+label+" native pose sample count")
				check(row["peak_pose_movement_m"] > .009, age+"/"+label+" upper animation actually moved")
				check(s.get_bone_count() == 13, age+"/"+label+" exact skeleton bone count")
				check(anim.get_animation("idle") == library.get_animation("idle"), age+"/"+label+" exact shared resource identity")
				result[age]["stance"][label] = {
					"pose_evaluations": row["sample_calls"],
					"grounded_frames_after_settle": row["grounded_frames_after_settle"],
					"max_anchor_error_m": row["max_foot_error_m"],
					"max_world_sole_y_m": row["max_ground_sole_error_m"],
					"peak_native_hand_motion_m": row["peak_pose_movement_m"]}
			for label in ["clear","narrow","short_lintel"]:
				var passage: Dictionary = data[label]
				var body: CharacterBody3D = passage["body"]
				var expect_pass: bool = label == "clear" or (label == "short_lintel" and age=="child")
				check((body.position.z > 1.50) == expect_pass, age+"/"+label+" reaches destination only with clearance")
				check(bool(passage["touched"]) != expect_pass, age+"/"+label+" physical barrier contact only on block")
				check(body.is_on_floor() and absf(body.position.y) < EPS, age+"/"+label+" verifies floor support")
				result[age]["doors"][label] = {"design_opening_width_m":passage["door_width_m"],
					"design_lintel_m":passage["door_lintel_m"],"physical_contact":passage["touched"],
					"passed":body.position.z > 1.50, "final_z_m":body.position.z}
			# Sweep the physically clear width from the same approach, once
			# centered and once off-center. This checks the jamb collision
			# without claiming whether move_and_slide would steer around it.
			var pass_row: Dictionary = data["clear"]
			var clear_body: CharacterBody3D = pass_row["body"]
			var centered_start := Transform3D(Basis.IDENTITY, Vector3(pass_row["lane_x"],.02,ORIGIN_Z))
			var offset_start := centered_start.translated(Vector3(.11,0,0))
			var motion := Vector3(0,0,2.5)
			check(not clear_body.test_move(centered_start,motion,null,.001,false), age+" centered native motion sweep fits")
			var offcenter_hit := clear_body.test_move(offset_start,motion,null,.001,false)
			check(offcenter_hit, age+" offset native motion sweep hits jamb")
			result[age]["doors"]["off_center_sweep_hit"] = offcenter_hit
			result[age]["descriptor"] = {"height_m":profile["height_m"],"radius_m":profile["capsule_radius_m"],
				"native_sole_span_m":absf(float(profile["sides"]["L"]["sole"]["anchor_m"][0])-float(profile["sides"]["R"]["sole"]["anchor_m"][0]))}
		var air: CharacterBody3D = lanes["unsupported"]["body"]
		check(not air.is_on_floor() and air.position.y < -.30,"no-floor negative really fell")
		var output := {"schema":"orom.age-envelope-headless-witness/1","godot":Engine.get_version_info(),
			"physics_ticks":tracker_frame, "assertions":assertions, "failed":failures,
			"distinct_native_capsule_resources":shape_cache.size(), "compact_profile_bytes":221,
			"intentional_bad_support_variant":negative_support_track,
			"intentional_fake_motion_variant":fake_pose_motion,
			"staged":result, "no_floor_final_y_m":air.position.y,
			"scope":"13 semantic, unskinned bones; torso capsule; static support and isolated driven translation; no authored locomotion, mesh or level"}
		var file := FileAccess.open(log_dir.path_join("physics-receipt.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify(output,"\t",true,true)+"\n")
		file = null
		for failure in failures:
			printerr("AGE_ENVELOPE FAIL: ",failure)
		print("AGE_ENVELOPE assertions=",assertions," failed=",failures.size()," fixed_ticks=",tracker_frame)
		get_tree().quit(0 if failures.is_empty() else 3)

	func _physics_process(delta: float) -> void:
		tracker_frame += 1
		for age in AGES:
			var profile: Dictionary = profiles[age]
			var data: Dictionary = lanes[age]
			for label in STAND_LANE:
				drive(data[label],delta,false)
				sample_stance(age,label,profile,data[label])
			# These are separate physics-only tests and do not use the stance
			# animation, so sliding the test body cannot imply a walking gait.
			for label in ["clear","narrow","short_lintel"]:
				drive(data[label],delta,tracker_frame > 30)
			if tracker_frame == 51 or tracker_frame == 104:
				check(is_equal_approx(data["near_far_near"]["last_sample_seconds"],50.0/FPS),age+" skipped true LOD evaluation")
			if tracker_frame >= 105:
				var near: Dictionary = data["always_near"]
				var reinstate: Dictionary = data["near_far_near"]
				check(contact_position(near,"Hand_L").distance_to(contact_position(reinstate,"Hand_L")) < 0.00005,age+" resumed same clip phase "+str(tracker_frame))
		drive(lanes["unsupported"],delta,false)
		if tracker_frame == FRAMES:
			set_physics_process(false)
			report()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2 or (args.size() == 2 and args[1] not in ["bad-support","fake-motion"]):
		printerr("Usage: --script res://bench.gd -- absolute_output_dir [bad-support|fake-motion]")
		quit(2)
		return
	root.add_child.call_deferred(Bench.new())
