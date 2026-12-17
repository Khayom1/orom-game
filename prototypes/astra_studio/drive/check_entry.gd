extends SceneTree
# Exercise every sample, including sequential evaluation, to catch accumulated
# actor-root motion that key-frame-only contact sheets could miss.
func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var entry := preload("res://entry.gd").new()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var source := ProjectSettings.globalize_path("res://../out/actor/player.glb")
	if doc.append_from_file(source,state) != OK:
		quit(1)
		return
	entry.actor = doc.generate_scene(state)
	root.add_child(entry.actor)
	entry.skeleton = entry.actor.find_children("*","Skeleton3D",true,false)[0]
	entry.player = entry.actor.find_children("*","AnimationPlayer",true,false)[0]
	entry.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	entry.player.play("sit_down_chair")
	var head: Vector3
	var hip: Vector3
	for i in 72:
		entry.pose(i/18.)
		head = entry.point(entry.bone("Head"))
		hip = entry.point(entry.bone("Pelvis"))
		if not hip.is_finite() or not head.is_finite() or hip.y < .48 or head.y < .94 or head.y > 1.72:
			push_error("Invalid driver location %d, %s, %s" % [i, hip, head])
			quit(1)
			return
	print("Seated hip ",hip,", head ",head)
	quit(0 if hip.distance_to(Vector3(-.36,.527,.042)) < .015 and head.y < 1.30 else 1)
