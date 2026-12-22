extends SceneTree
## Tangible activity objects and real rig contact poses; does not replace AI tests.
const NPC = preload("res://game/npc.gd")
const Activity = preload("res://game/resident_activity.gd")
var checks: Array[Dictionary] = []
var world: Node3D
var npc: CharacterBody3D
var activity: Node3D
var observer: CharacterBody3D

func _initialize() -> void:
	_run.call_deferred()

func check(title: String, ok: bool, detail: Variant = "") -> void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))

func steps(count: int) -> void:
	for i in count:
		activity.tick(1.0/60.0)
		npc.avatar.update_motion(1.0/60.0,npc.velocity,false,false,true,npc.facing,false)
		await process_frame

func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	npc = NPC.new()
	npc.model_index = 2
	npc.position = Vector3(0,0,2)
	world.add_child(npc)
	observer = CharacterBody3D.new()
	observer.position = Vector3(3,0,3)
	world.add_child(observer)
	activity = Activity.new()
	activity.automatic = false
	world.add_child(activity)
	activity.setup(npc,observer)
	await process_frame
	check("inactive resident creates no props or extra viewport",activity.phone_prop==null and activity.rod_prop==null and activity.find_children("*","SubViewport",true,false).is_empty())
	npc.state = "phone"
	npc.route.assign([Vector3(1,0,2)])
	await steps(12)
	check("walking to phone destination does not create floating handset",activity.phone_prop==null)
	npc.route.clear()
	await steps(60)
	check("settled phone activity has real world handset",activity.phone_prop!=null and activity.phone_prop.visible and activity.phone_amount>0.99 and npc.avatar._phone_weight>0.95,activity.diagnostics())
	check("resident phone can be photographed by main phone lens",activity.phone_prop.find_children("*","GeometryInstance3D",true,false).all(func(m):return m.layers==1))
	var rig: Skeleton3D = npc.avatar.skeleton
	var wrist: Vector3 = rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
	var grip: Vector3 = activity.phone_prop.to_global(activity.PhoneModel.GRIP_OFFSET)
	check("real phone wrist reaches intended grip",wrist.distance_to(grip)<0.025,{"wrist":wrist,"grip":grip,"distance":wrist.distance_to(grip)})
	check("authored phone animation is selected",npc.avatar.animator.current_animation=="phone_text",npc.avatar.animator.current_animation)
	var left_hand := rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 L Hand")).origin
	check("unused texting arm rests below and beside phone focus",left_hand.y < activity.phone_prop.global_position.y-0.35 and left_hand.x < npc.global_position.x-0.22,{"left_wrist":left_hand,"phone":activity.phone_prop.global_position})
	npc.facing = PI*.5
	await steps(45)
	var held_offset: Vector3 = activity.phone_prop.global_position-npc.global_position
	check("handset follows actual resident facing",held_offset.x < -0.30 and held_offset.y>1.2 and held_offset.y<1.4,held_offset)
	npc.state = "flee"
	npc.velocity = Vector3(0,0,-2.5)
	await steps(30)
	check("urgent escape stows phone and releases contact pose",not activity.phone_prop.visible and npc.avatar._phone_weight<0.02)
	npc.velocity = Vector3.ZERO
	npc.facing = 0.0
	npc.state = "fish"
	await steps(70)
	check("angler owns real pole reel line and float",activity.rod_prop!=null and activity.rod_prop.visible and activity.fishing_line.visible and activity.bobber.visible and activity.line_mesh.get_surface_count()==1,activity.diagnostics())
	check("fishing pose uses two actual hand contacts",npc.avatar._drive_weight>0.95 and npc.avatar._drive_targets.size()==2)
	var shaft: Vector3 = (activity.rod_prop.global_basis*activity.POLE_DIRECTION).normalized()
	var grip_distances := []
	var fingers_grip := true
	for side in ["R","L"]:
		var digit := rig.get_bone_global_pose(rig.find_bone("Bip01 %s Finger22"%side))
		var tip := rig.global_transform*(digit.origin+digit.basis.x*0.018)
		var relative: Vector3 = tip-activity.rod_prop.global_position
		var radial := (relative-shaft*relative.dot(shaft)).length()
		grip_distances.append({"side":side,"radial":radial,"tip":tip,"wrist":rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 %s Hand"%side)).origin,"goal":npc.avatar._drive_targets[0 if side=="R" else 1]})
		fingers_grip = fingers_grip and radial<0.085
	check("both curled finger tips actually wrap near fishing shaft",fingers_grip,grip_distances)
	check("bobber moves at waterline beyond shore",activity.float_position.z < -1.7 and absf(activity.float_position.y)<0.05,activity.float_position)
	check("line begins on authored pole tip",activity.tip_position.distance_to(activity.rod_prop.to_global(activity._pole_point(activity.POLE_LENGTH)))<0.001)
	observer.global_position = npc.global_position.lerp(activity.float_position,0.6)
	observer.global_position.y = -0.4
	await steps(4)
	check("swimmer in casting lane immediately retracts visible line",activity.fish_blocked and not activity.fishing_line.visible and not activity.bobber.visible and activity.rod_prop.visible,activity.diagnostics())
	observer.position = Vector3(4,0,4)
	await steps(5)
	check("angler resumes line only after water clears",not activity.fish_blocked and activity.fishing_line.visible)
	observer.position = Vector3(80,0,80)
	await steps(30)
	check("distant props and hand solvers are culled",not activity.rod_prop.visible and not activity.phone_prop.visible and not activity.fishing_line.visible and npc.avatar._drive_weight<0.02,activity.diagnostics())
	observer.position = Vector3(3,0,3)
	npc.state = "phone"
	await steps(40)
	check("returning activity reuses its finite handset",activity.phone_prop.visible and activity.find_children("ResidentHandset","Node3D",true,false).size()==1 and activity.find_children("*","SubViewport",true,false).is_empty())
	var all_ok := true
	for item in checks:all_ok=all_ok and item.passed
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/resident-activity.json",FileAccess.WRITE).store_string(JSON.stringify({"engine":Engine.get_version_info().string,"scope":"Godot real model, rig and props; separate resident AI/navigation tests remain authoritative","checks":checks,"passed":all_ok},"\t"))
	if all_ok:print("OROM_RESIDENT_ACTIVITY_OK: actual handheld props, pose, casting lane and finite LOD")
	quit(0 if all_ok else 1)
