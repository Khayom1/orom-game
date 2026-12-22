extends "res://qa/yozgand_market_day_test.gd"
## Stock Solo market seller, driven through the public presentation interface.
## Checks skin only. Customer queue/transactions have a separate director test.
func bone(avatar:Node3D, limb:String)->Vector3:
	var rig:Skeleton3D=avatar.skeleton
	return rig.to_global(rig.get_bone_global_pose(int(avatar._bones[limb])).origin)

func run()->void:
	root.size=Vector2i(640,360)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	game=current_scene as Node3D
	var btn:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(btn) and btn.is_visible_in_tree(),"stock Solo button"):await end();return
	var pt:=root.get_final_transform()*btn.get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pt;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await process_frame
	for _i in 1600:
		await process_frame
		session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active():break
	if not check(is_instance_valid(session) and session.active(),"Solo running"):await end();return
	director=session.world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(director),"actual district jobs director"):await end();return
	seek(530)
	place(session.world.panj.approach_origin)
	for _i in 360:
		await physics_frame
		if director.anchors.has(&"seller"):break
	if not check(director.anchors.has(&"seller"),"real Panj bazaar streamed"):await end();return
	var posts:PackedVector3Array=director.anchors[&"seller"]
	place(posts[1]+Vector3(0,0,7))
	await frames(150)
	var seller:CharacterBody3D=director.workers.get(&"seller")
	if not check(is_instance_valid(seller) and seller.is_on_floor(),"stock seller supported near counter"):await end();return
	var av:Node3D=seller.avatar
	if not check(is_instance_valid(av) and av.ready_for_animation and av.has_method("set_market_activity"),"actual skinned seller"):await end();return
	# Isolate the presenter after following the real Solo entry; no artificial
	# hand or bone modifications. All poses below are the normal avatar update.
	seller.set_physics_process(false);director.set_physics_process(false)
	var yaw:float=seller.facing
	var target:=av.to_global(Vector3(-.13,1.12,.43))
	var base:=seller.global_transform
	var offer_closest:=INF
	var offer_end:=INF
	var max_hand_step:=0.
	var grounded_drift:=0.
	var repeated_peaks:=0
	var last_reach:=false
	var previous:=bone(av,"R Hand")
	var previous_body:=seller.global_position
	var end_angle:=0.
	var max_skin_turn:=0.
	var previous_yaw:=av.rotation.y
	var head_a:Quaternion
	var head_b:Quaternion
	var peak_strength:=0.
	var left_start:Vector3
	for i in 260:
		var kind:=&"wait" if i<20 else (&"browse" if i<73 else &"offer")
		av.set_market_activity(kind,target)
		av.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,false)
		var hand:=bone(av,"R Hand")
		if i>73:
			var d:=hand.distance_to(target)
			offer_closest=minf(offer_closest,d)
			offer_end=d
			max_hand_step=maxf(max_hand_step,previous.distance_to(hand))
			var peak:bool=av._market_layer.z>.80
			if peak and not last_reach:repeated_peaks+=1
			last_reach=peak
			peak_strength=maxf(peak_strength,av._market_layer.z)
		if i==19:head_a=av.skeleton.get_bone_global_pose(int(av._bones.Head)).basis.get_rotation_quaternion()
		if i==60:head_b=av.skeleton.get_bone_global_pose(int(av._bones.Head)).basis.get_rotation_quaternion()
		previous=hand
		max_skin_turn=maxf(max_skin_turn,absf(angle_difference(previous_yaw,av.rotation.y)))
		previous_yaw=av.rotation.y
		grounded_drift=maxf(grounded_drift,previous_body.distance_to(seller.global_position))
		await physics_frame
	check(offer_closest<.18 and offer_end>offer_closest+.14,"offer approaches and withdraws the right wrist at the counter")
	check(repeated_peaks==1 and peak_strength>.90 and av._market_age>2.7,"repeated updates produce exactly one reach, not a looping hand")
	check(max_hand_step<.095,"continuous offer with no one-tick hand pop")
	check(grounded_drift<.001 and seller.global_transform.is_equal_approx(base),"no capsule translation or rotation from gestures")
	check(max_skin_turn<.040 and head_a.angle_to(head_b)>.025,"head scan and bounded visual turn")
	av.set_market_activity(&"receive",target)
	var rx_dist:=INF
	for i in 130:
		av.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,false)
		rx_dist=minf(rx_dist,bone(av,"R Hand").distance_to(target))
		await physics_frame
	check(rx_dist<.18 and av._market_receive>.95,"customer's receiving hand reaches the same point")
	av.set_market_activity(&"carry_bag")
	var left_gap:=INF
	for i in 80:
		av.update_motion(1./60.,Vector3(0,0,1.1),false,false,true,yaw,false)
		if i>45:left_gap=minf(left_gap,av.to_local(bone(av,"L Hand")).x)
		await physics_frame
	check(av._market_layer.w>.95 and av.active_clip in ["walk","stroll"] and left_gap>.15,"filled left hand remains out of walking legs")
	av.set_market_activity(&"")
	for i in 95:
		av.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,false)
		await physics_frame
	check(av._market_layer==Vector4.ZERO,"market overlay released after departure")
	# Make a real quarter-turn over Panj pavement; check rendered shoe positions
	# against their individually held plant, and compare the lighter foot's lift.
	var across:=av.to_global(Vector3(1.2,1.05,.12))
	var sides:={}
	var stance_error:=0.
	var swing_lift:=0.
	var relative_swing:=0.
	var steps_n:=0
	var prior_side:=""
	var stage_heading:=av.rotation.y
	var rest_y:Dictionary={}
	for side:String in ["L","R"]:
		var id:int=av._bones[side+" Foot"]
		rest_y[side]=(av.skeleton.global_transform*(av.skeleton.get_bone_global_pose(id)*av.SOLE_MARKER)).y
	av.set_market_activity(&"browse",across)
	for i in 133:
		av.update_motion(1./60.,Vector3.ZERO,false,false,true,yaw,false)
		if not av._market_plants.is_empty():
			var stance:String=av._market_stance
			if stance!=prior_side:prior_side=stance;steps_n+=1
			sides[stance]=true
			var id:int=av._bones[stance+" Foot"]
			var sole:Vector3=av.skeleton.global_transform*(av.skeleton.get_bone_global_pose(id)*av.SOLE_MARKER)
			var anchor:Vector3=av._market_plants[stance]
			if not av._market_settling:
				stance_error=maxf(stance_error,Vector2(sole.x-anchor.x,sole.z-anchor.z).length())
			var swing:String="L" if stance=="R" else "R"
			var swing_id:int=av._bones[swing+" Foot"]
			var s:Vector3=av.skeleton.global_transform*(av.skeleton.get_bone_global_pose(swing_id)*av.SOLE_MARKER)
			swing_lift=maxf(swing_lift,s.y-rest_y[swing])
			relative_swing=maxf(relative_swing,s.y-(av._market_plants[swing] as Vector3).y)
		await physics_frame
	var turn_angle:=absf(angle_difference(stage_heading,av.rotation.y))
	check(turn_angle>1.05 and steps_n>=2 and sides.size()==2,"side-facing counter produces alternating pivot feet, not a rigid spin")
	check(swing_lift>.020 and stance_error<.075,"lighter shoe lifts while supporting shoe stays on its plant")
	print("MARKET_FEET ",JSON.stringify({"turn_deg":rad_to_deg(turn_angle),"steps":steps_n,"swing_from_plant_m":relative_swing,"worst_plant_error_m":stance_error,"max_swing_lift_m":swing_lift}))
	var guest:=Node3D.new();guest.set_meta(&"district_job",&"customer");root.add_child(guest)
	var patron:=preload("res://game/character_visual.gd").new()
	patron.model_index=0;guest.add_child(patron)
	check(patron.ready_for_animation and patron.arms==null and session.visitor.avatar.arms!=null,"alternate patron skin omits first-person arms; local player keeps them")
	guest.queue_free()
	print("MARKET_MOTION_METRICS ",JSON.stringify({"closest_offer_m":offer_closest,"retracted_m":offer_end,"closest_receive_m":rx_dist,"max_hand_step_m":max_hand_step,"max_root_drift_m":grounded_drift,"max_skin_yaw_step_deg":rad_to_deg(max_skin_turn),"carry_hand_clearance_x_m":left_gap,"single_reach_peaks":repeated_peaks}))
	print("PANJ_MARKET_ANIMATION ",passed,"/",passed+failed)
	await end()
