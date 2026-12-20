extends "res://qa/yozgand_solo_walk_recovery_test.gd"
## Compare the exact same stock Solo path with --baseline on the parent.
## Only avatar animation may differ: floor, capsule, camera and inputs do not.
const Visual=preload("res://game/character_visual.gd")

func _angle(heading:float, target:float)->float:return absf(rad_to_deg(angle_difference(heading,target)))

func _chart_actor(tag:String,start:Vector3,key:Key)->void:
	await place(start)
	actor.yaw=PI
	move_key(KEY_W,true)
	await ticks(100)
	var previous:=actor.global_position
	var target:=PI*.50
	if key==KEY_S:target=PI
	var prev_y:float=actor.avatar.rotation.y
	var angular_peak:=0.
	var first_turn_frame:=-1
	var heading_resolved:=-1
	var contact_samples:=0
	var slip:Array[float]=[]
	var in_turn_slip:Array[float]=[]
	var soles:={}
	var body_track:Array[String]=[]
	var camera_track:Array[String]=[]
	var shape_track:Array[String]=[]
	var floor_samples:=0
	move_key(KEY_W,false);move_key(key,true)
	for i in 64:
		await physics_frame
		var p:=actor.global_position
		var step:Vector3=(p-previous).slide(Vector3.UP)
		previous=p
		body_track.append(str(p))
		camera_track.append(str(actor.camera.global_transform))
		shape_track.append(str(actor.collision_shape.transform))
		floor_samples+=int(actor.is_on_floor())
		var at:float=actor.avatar.rotation.y
		var changed:=_angle(prev_y,at)
		prev_y=at
		angular_peak=maxf(angular_peak,changed)
		if first_turn_frame<0 and changed>.7:first_turn_frame=i
		if first_turn_frame>=0 and heading_resolved<0 and _angle(at,target)<6.:
			heading_resolved=i-first_turn_frame
		for side in [-1.,1.]:
			var contact:Dictionary=actor.avatar.get_foot_contact(side)
			var supported:bool=contact.get("supported",false)
			if supported and soles.has(side):
				var sole:Vector3=contact.sole
				var last:Vector3=soles[side]
				var ts:=Vector2(sole.x-last.x,sole.z-last.z).length()*60.
				if first_turn_frame>=0 and i-first_turn_frame<=18:in_turn_slip.append(ts)
				if step.length()>.01:
					slip.append(ts);contact_samples+=1
			if supported:soles[side]=contact.sole
			else:soles.erase(side)
	move_key(key,false)
	await ticks(30)
	slip.sort();in_turn_slip.sort()
	print("PIVOT_ACTOR ",JSON.stringify({"tag":tag,"peak_deg":angular_peak,
		"first_turn_frame":first_turn_frame,"settle_under_6deg_frames":heading_resolved,
		"floor_frames":floor_samples,"walking_sole_pairs":contact_samples,
		"pivot_pairs":in_turn_slip.size(),"pivot_slip_p50":in_turn_slip[in_turn_slip.size()/2] if not in_turn_slip.is_empty() else -1.,
		"pivot_slip_p90":in_turn_slip[int(.9*float(in_turn_slip.size()-1))] if not in_turn_slip.is_empty() else -1.,
		"walking_slip_p50":slip[slip.size()/2] if not slip.is_empty() else -1.,
		"body_hash":str(body_track).sha256_text(),"camera_hash":str(camera_track).sha256_text(),
		"capsule_hash":str(shape_track).sha256_text()}))
	check(floor_samples==64 and contact_samples>8 and first_turn_frame>=0,"native route stayed grounded and had measurable shoe support: "+tag)
	if not "--baseline" in OS.get_cmdline_user_args() and key==KEY_S:
		check(angular_peak<=13.1 and heading_resolved>0 and heading_resolved<=32,"controlled 180° grounded turn settles promptly through real Solo input")

func _peer_skin_test() -> void:
	# An actual authored resident skin, independent of the player input path;
	# replay a commanded antipode without changing its transform or physics.
	var av:=Visual.new()
	av.model_index=4
	root.add_child(av)
	av.global_position=actor.global_position+Vector3(0.,0.,.01)
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	for k in 40:av.update_motion(1./60.,Vector3.ZERO,false,false,true,-PI,false)
	var previous:=av.rotation.y
	var travel:=0.
	var rate_peak:=0.
	for i in 42:
		av.update_motion(1./60.,Vector3.ZERO,false,false,true,.001 if i%2==0 else -.001,false)
		var at:float=av.rotation.y
		var d:=angle_difference(previous,at)
		previous=at
		rate_peak=maxf(rate_peak,absf(rad_to_deg(d)))
		travel+=d
	var end:=_angle(av.rotation.y,PI)
	print("PIVOT_NPC ",JSON.stringify({"peak_deg":rate_peak,"net_turn_deg":rad_to_deg(travel),"remaining_deg":end,
		"authored_skin":av.ready_for_animation}))
	if not baseline:check(av.ready_for_animation and rate_peak<=13.1 and end<2.5,"authored NPC tolerates alternating antipodal headings without twitching")
	# Face/camera modes must keep their original stock easing, not a pivot.
	for mode in ["first_person","phone","seat","water","crouch","off_floor","distant_lod"]:
		av.set_instant_vehicle_pose(mode=="seat")
		av.set_crouch_walk_pose(.85 if mode=="crouch" else 0.)
		av.held_pose_update=(func(_t:float):pass) if mode=="phone" else Callable()
		av.rotation.y=0.
		var dt:=.066 if mode=="distant_lod" else 1./60.
		av.update_motion(dt,Vector3.ZERO,mode=="seat",mode=="water",mode!="off_floor",.001,mode=="first_person")
		var normal_step:=_angle(0.,lerp_angle(0.,PI+.001,1.-exp(-13.*dt)))
		check(absf(_angle(0.,av.rotation.y)-normal_step)<.015,"original turn policy preserved for "+mode)
	av.free()

func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"native Title to real Solo"):await finish();return
	actor=s.visitor
	var at:=floor_at(-520.,-534.)
	await _chart_actor("90",at,KEY_A)
	await _chart_actor("180",at,KEY_S)
	await _peer_skin_test()
	await finish()
