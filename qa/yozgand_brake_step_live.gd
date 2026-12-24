extends "res://qa/yozgand_world_physics_stress.gd"
## The production character and Farhod stop under their own movement code.
## The observer travels near Farhod between samples; the NPC is never driven.
func walk(pressed:bool)->void:
	var input:=InputEventKey.new();input.keycode=KEY_W;input.physical_keycode=KEY_W;input.pressed=pressed
	Input.parse_input_event(input);Input.flush_buffered_events()
func run()->void:
	if not check(await mount_solo(),"stock title touched, Solo and fleet ready"):quit(1);return
	var host:Node3D=world.get_node_or_null("SoloVergeWalk")
	if not check(is_instance_valid(host) and host.route_points.size()>=10,"normal resident route loaded"):quit(1);return
	place(Vector3(-520.,world.visit_floor_at(-520.,-534.)+.08,-534.))
	await ticks(25)
	var got_player:=false
	var natural:=0
	var stepcount:=0
	var player_worst:=0.
	for lap in 4:
		walk(true);await ticks(50+7*lap);walk(false)
		for frame in 65:
			await physics_frame
			var av:Node3D=actor.avatar
			if not av._brake_from.is_empty():
				got_player=true;stepcount+=1
				if av._brake_age<.195:
					var foot:int=av._bones[av._brake_load+" Foot"]
					var src:Vector3=av._brake_from[av._brake_load]
					var sole:Vector3=av.skeleton.global_transform*(av.skeleton.get_bone_global_pose(foot)*av.SOLE_MARKER)
					player_worst=maxf(player_worst,Vector2(sole.x-src.x,sole.z-src.z).length())
		if got_player:break
	check(got_player and stepcount>=15 and player_worst<.05,"stock visitor walk input and release use planted recovery")
	# Repeat the same physical walk, then resume during the first planted phase.
	walk(true);await ticks(65);walk(false)
	var live:Node3D=actor.avatar
	var captured:=false
	for frame in 50:
		await physics_frame
		if not live._brake_from.is_empty() and live._brake_age>.045:
			captured=true
			break
	var before:=actor.global_position
	var resume_frames:=0
	var restart_max:=0.
	var previous:={}
	for side:String in ["L","R"]:
		previous[side]=live.skeleton.global_transform*(live.skeleton.get_bone_global_pose(live._bones[side+" Foot"])*live.SOLE_MARKER)
	walk(true)
	for i in 17:
		await physics_frame
		if live._brake_restart and not live._brake_from.is_empty():resume_frames+=1
		for side:String in ["L","R"]:
			var pos:Vector3=live.skeleton.global_transform*(live.skeleton.get_bone_global_pose(live._bones[side+" Foot"])*live.SOLE_MARKER)
			if i<=8:restart_max=maxf(restart_max,pos.distance_to(previous[side]))
			previous[side]=pos
	walk(false)
	check(captured and resume_frames in range(4,10) and actor.global_position.distance_to(before)>.20 and live._brake_from.is_empty() and restart_max<.13,"rapid re-press blends from last planted pose without holding input or foot past restart")
	var market:Node=world.get_node("DistrictMarketLife");market.clock.elapsed=0.
	var q:Vector2=host.route_points[-1]+Vector2(2.8,2.)
	place(Vector3(q.x,world.visit_floor_at(q.x,q.y)+.09,q.y))
	var npc_peak:=0.
	var natural_steps:=0
	var frames_seen:=0
	for i in 5500:
		await physics_frame
		if not is_instance_valid(host.resident):continue
		var resident:CharacterBody3D=host.resident
		var av:Node3D=resident.avatar
		if not is_instance_valid(av):continue
		if not av._brake_from.is_empty():
			natural+=1
			natural_steps=maxi(resident.completed_legs,natural_steps)
			frames_seen+=1
			if av._brake_age<.195:
				var id:int=av._bones[av._brake_load+" Foot"]
				var from:Vector3=av._brake_from[av._brake_load]
				var sole:Vector3=av.skeleton.global_transform*(av.skeleton.get_bone_global_pose(id)*av.SOLE_MARKER)
				npc_peak=maxf(npc_peak,Vector2(sole.x-from.x,sole.z-from.z).length())
		if natural>=21:break
	check(natural>=15 and npc_peak<.05,"Farhod reaches a real route stop, plants and recovers without QA steering")
	print("LIVE_BRAKE ",JSON.stringify({"player_active_frames":stepcount,"player_max_drift_m":player_worst,"restart_frames":resume_frames,"restart_peak_shoe_step_m":restart_max,"npc_active_frames":frames_seen,"npc_completed_legs":natural_steps,"npc_max_drift_m":npc_peak,"passes":checks-failures,"checks":checks}))
	game.return_to_menu()
	await ticks(16)
	quit(1 if failures>0 else 0)
