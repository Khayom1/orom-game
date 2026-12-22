extends SceneTree
## Exercise actual imported skins, animation sampling, IK and first-person mode.

const CharacterVisual = preload("res://game/character_visual.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("OROM_CHARACTER_FAIL: " + message)


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	for model_index in CharacterVisual.MODELS.size():
		var visual := CharacterVisual.new()
		visual.model_index = model_index
		scene.add_child(visual)
		await process_frame
		check(visual.ready_for_animation, "model %d loads a real skin and motion" % model_index)
		if not visual.ready_for_animation:
			continue
		check(visual.skeleton.get_bone_count() >= 60, "model has a deforming humanoid skeleton")
		check(visual.animator.has_animation("walk") and visual.animator.has_animation("sit_chair_idle"), "authored walk and seated clips")
		var thigh: int = visual.skeleton.find_bone("Bip01 R Thigh")
		var pelvis: int = visual.skeleton.find_bone("Bip01 Pelvis")
		var initial: Quaternion = visual.skeleton.get_bone_pose_rotation(thigh)
		var maximum_change: float = 0.0
		for frame in range(120):
			visual.update_motion(1.0 / 60.0, Vector3(0.0, 0.0, -1.4), false, false, true, 0.0, false, 0.0)
			maximum_change = maxf(maximum_change, initial.angle_to(visual.skeleton.get_bone_pose_rotation(thigh)))
		check(maximum_change > 0.15, "walking actually changes the leg bones")
		var hips: Vector3 = visual.skeleton.get_bone_global_pose(pelvis).origin
		check(absf(hips.x) < 0.001 and absf(hips.z) < 0.001, "animation cannot drift away from the physics body")
		check(visual.position.is_equal_approx(Vector3.ZERO), "visuals do not move the owning character")
		visual.set_gaze_target(Vector3(1.0, 1.6, -3.0))
		for frame in range(240):
			visual.update_motion(1.0 / 60.0, Vector3.ZERO, true, false, true, 0.0, false, 0.0)
		hips = visual.skeleton.get_bone_global_pose(pelvis).origin
		check(hips.y < 0.75, "seating lowers the hips through the authored motion")
		check(hips.z < -0.38 and hips.z > -0.55, "seated hips stay over the seat behind the standing foot marker")
		visual.update_motion(1.0 / 60.0, Vector3(0.0, 0.0, -1.4), false, false, true, 0.0, false, 0.0)
		visual.update_motion(1.0 / 60.0, Vector3(0.0, 0.0, -1.4), false, false, true, 0.0, false, 0.0)
		check(visual.active_clip == "walk", "input cancels the stand-up transition")
		visual.play_action("greet")
		visual.update_motion(1.0 / 60.0, Vector3(0.0, 0.0, -1.4), false, false, true, 0.0, false, 0.0)
		check(visual.action_name == "", "movement cancels autonomous gestures")
		visual.update_motion(1.0 / 60.0, Vector3(0.0, 0.0, -3.8), false, false, true, 0.0, false, 0.4)
		check(visual.active_clip == "run", "each character has an authored running cycle")
		# Ground contact must use an articulated crouch, rather than pulling only
		# the hand toward an unreachable point from standing shoulder height.
		for frame in range(90):
			visual.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, 0.0, false, 0.0)
		var foot_id: int = visual.skeleton.find_bone("Bip01 R Foot")
		var foot_before: Vector3 = visual.skeleton.get_bone_global_pose(foot_id).origin
		var hip_before: float = visual.skeleton.get_bone_global_pose(pelvis).origin.y
		visual.set_interaction_target(visual.global_transform * Vector3(-0.26, 0.10, 0.46))
		visual.play_action("touch")
		for frame in range(34):
			visual.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, 0.0, false, 0.0)
		check(visual.skeleton.get_bone_global_pose(pelvis).origin.y < hip_before - 0.3, "ground interaction lowers the hips")
		check(visual.skeleton.get_bone_global_pose(foot_id).origin.distance_to(foot_before) < 0.08, "leg IK keeps the foot at ground contact during a crouch")
		check(visual.hand_transform().origin.y < 0.65, "water touch actually reaches below knee height")
		for frame in range(50):
			visual.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, 0.0, false, 0.0)
		if model_index == 0:
			var contact_target: Vector3 = visual.global_transform * Vector3(-0.26, 0.10, 0.80)
			var event_probe: Dictionary = {}
			var on_action: Callable = func(kind: String, phase: String) -> void:
				if kind == "pickup" and phase == "contact":
					event_probe["contact"] = visual.hand_transform().origin
				elif kind == "pickup" and phase == "finished":
					event_probe["finished"] = true
					visual.play_action("greet")
			visual.action_event.connect(on_action)
			visual.set_interaction_target(contact_target)
			visual.play_action("pickup")
			for frame in range(65):
				visual.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, 0.0, true, 0.0)
				if event_probe.has("contact") and not event_probe.has("sampled"):
					event_probe["sampled"] = visual.hand_transform().origin
				if event_probe.has("finished"):
					break
			check(event_probe.has("sampled") and (event_probe["contact"] as Vector3).distance_to(event_probe["sampled"]) < 0.0001,
				"contact observers receive this frame's evaluated first-person hand")
			check(event_probe.has("contact") and (event_probe["contact"] as Vector3).distance_to(contact_target) < 0.15,
				"ground pickup contact reaches a pebble within the physical interaction range")
			check(event_probe.has("finished") and visual.action_name == "greet",
				"finished callbacks can start an action without stale state overwriting it")
			visual.action_event.disconnect(on_action)
			visual.update_motion(1.0 / 60.0, Vector3(0, 0, -1.4), false, false, true, 0.0, true, 0.0)
		visual.set_carrying(true)
		for frame in range(60):
			visual.update_motion(1.0 / 60.0, Vector3.ZERO, false, false, true, 0.0, model_index == 0, 0.25)
		var hand: Transform3D = visual.hand_transform()
		check(hand.origin.is_finite() and hand.origin.length() < 2.0, "analytic arm IK and hand attachment remain finite")
		if model_index == 0:
			check(visual.arms.visible, "first-person uses the original skinned hands")
			var arm_hand: int = visual.arms_skeleton.find_bone("Bip01 R Hand")
			var body_hand: int = visual.skeleton.find_bone("Bip01 R Hand")
			check(visual.arms_skeleton.get_bone_global_pose(arm_hand).origin.distance_to(visual.skeleton.get_bone_global_pose(body_hand).origin) < 0.002,
				"first-person hands share the body pose without a second animation mixer")
			check(visual._meshes[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "head and torso are hidden in first person")
			visual.set_first_person(false)
			check(not visual.arms.visible, "third-person mode removes the duplicate arms")
		visual.queue_free()
		await process_frame
	if failures == 0:
		print("OROM_CHARACTER_OK: ", checks, " imported-skin, motion, seating, IK and camera checks")
	scene.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
