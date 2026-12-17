extends RefCounted
## Review clip only. Rocketbox chair motion with pelvis staging and two-bone IK.
var actor: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer

func bone(name: String) -> int:
	return skeleton.find_bone("Bip01 " + name)

func point(index: int) -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(index).origin)

func aim(index: int, child: int, target: Vector3) -> void:
	var joint := skeleton.get_bone_global_pose(index)
	var initial := skeleton.get_bone_global_pose(child).origin-joint.origin
	var desired := skeleton.to_local(target)-joint.origin
	joint.basis = Basis(Quaternion(initial.normalized(),desired.normalized())) * joint.basis
	skeleton.set_bone_global_pose(index,joint)

func reach(side: String, arm: bool, target: Vector3, pole: Vector3, weight: float) -> void:
	if weight < .001:
		return
	var a := bone(side + (" UpperArm" if arm else " Thigh"))
	var b := bone(side + (" Forearm" if arm else " Calf"))
	var c := bone(side + (" Hand" if arm else " Foot"))
	var origin := point(a)
	var p := point(c).lerp(target,weight)
	var u := origin.distance_to(point(b))
	var v := point(b).distance_to(point(c))
	var axis := (p-origin).normalized()
	var d := clampf(p.distance_to(origin),absf(u-v)+.001,u+v-.001)
	var h := (u*u+d*d-v*v)/(2*d)
	var offset := pole.slide(axis).normalized()*sqrt(maxf(u*u-h*h,0.))
	var end := skeleton.get_bone_global_pose(c).basis
	aim(a,b,origin+axis*h+offset)
	aim(b,c,origin+axis*d)
	if not arm:
		var foot := skeleton.get_bone_global_pose(c)
		foot.basis = end
		skeleton.set_bone_global_pose(c,foot)

func pose(t: float) -> void:
	var sit := smoothstep(.0,2.85,t)
	var turn := smoothstep(1.12,2.46,t)
	actor.global_position = Vector3.ZERO
	player.seek(sit * player.current_animation_length,true)
	actor.rotation.y = lerpf(-PI/2,-PI,turn)
	var hip := point(bone("Pelvis"))
	var slide := smoothstep(.36,2.18,t)
	var x := lerpf(-1.064,-.36,slide)
	var y := hip.y-.064*smoothstep(.7,1.44,t)
	actor.global_position += Vector3(x,y,lerpf(-.06,.042,slide))-hip
	# Duck under the door header before turning toward the dashboard.
	var spine := bone("Spine1")
	var pose_spine := skeleton.get_bone_global_pose(spine)
	var duck := .35*smoothstep(.45,1.1,t)*(1.-smoothstep(1.67,2.4,t))
	pose_spine.basis = Basis(Vector3.RIGHT,duck)*pose_spine.basis
	skeleton.set_bone_global_pose(spine,pose_spine)
	for side in ["L","R"]:
		var sign_x := -1. if side=="L" else 1.
		var foot_t := smoothstep(1.35,2.57,t) if side=="L" else smoothstep(.78,1.84,t)
		var ankle := Vector3(-1.09,.10,-.06-sign_x*.1).lerp(Vector3(-.36+sign_x*.112,.278,-.569),foot_t)
		ankle.y += .185*sin(PI*foot_t)
		var knee := Vector3(-1.,.2,0.).lerp(Vector3(sign_x*.15,.48,-1.),foot_t)
		reach(side,false,ankle,knee,smoothstep(.22,.79,t))
		var hand_t := smoothstep(2.,2.94,t) if side=="L" else smoothstep(1.54,2.48,t)
		reach(side,true,Vector3(-.36+sign_x*.16,.827,-.252),Vector3(sign_x*.45,-1.,.24),hand_t)

func record(studio, quick: bool) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path: String = studio.output.get_base_dir().path_join("actor/player.glb")
	if doc.append_from_file(path,state) != OK:
		return false
	actor = doc.generate_scene(state)
	studio.add_child(actor)
	skeleton = actor.find_children("*","Skeleton3D",true,false)[0]
	player = actor.find_children("*","AnimationPlayer",true,false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play("sit_down_chair")
	studio.view("angle")
	studio.output = studio.output.path_join("entry")
	DirAccess.make_dir_recursive_absolute(studio.output)
	for i in range(0,72,12 if quick else 1):
		var t := i/18.
		pose(t)
		studio.rig.panel("DoorFL",1.-smoothstep(2.79,3.86,t))
		var ease := smoothstep(.34,3.91,t)
		studio.cam.look_at_from_position(Vector3(-4.9,1.54,1.48).lerp(Vector3(-4.22,1.66,.22),ease),Vector3(-.53,.845,-.055))
		studio.cam.fov = lerpf(29.,25.,ease)
		await studio.save_frame("%04d"%i)
	return true
