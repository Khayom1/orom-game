extends SceneTree
## Exercise the real primary district, real Astra chassis and the mobile tap path.
const DOOR_Z:=[.061,.061,.941,.941]
# Premium model: approved front hip and rear bench, including its -.037m registration.
const SEATS:=[Vector3(-.36,.446,.005),Vector3(.36,.446,.005),Vector3(-.405,.47,.74),Vector3(.405,.47,.74)]
const DRIVER_ACTIONS:=[&"accelerate",&"brake",&"reverse",&"horn",&"lights"]
var checks:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func check(value:bool,detail:String)->void:
	checks+=1
	if not value:
		failed+=1
		printerr("DISTRICT_SEATS_FAIL: ",detail)
func ticks(n:int)->void:
	for _i:int in n:await physics_frame
func curb(car:RigidBody3D,seat:int)->Vector3:
	var h:Vector3=car.get_meta("hull_dims")
	var datum:Vector3=car.get_visual_datum_local_m()
	return car.to_global(datum+Vector3((-1. if seat%2==0 else 1.)*(h.x*.5+.63),.055,DOOR_Z[seat]))
func go(actor:CharacterBody3D,at:Vector3)->void:
	actor.global_position=at;actor.last_safe_position=at;actor.velocity=Vector3.ZERO
func exit_clear(s:CanvasLayer,car:RigidBody3D,seat:int,extra:=Vector2.ZERO)->bool:
	var pos:=curb(car,seat)+car.global_basis*Vector3(extra.x*(-1. if seat%2==0 else 1.),0.,extra.y)
	var floor_y:float=s.world.visit_floor_at(pos.x,pos.z)
	var state:PhysicsDirectSpaceState3D=car.get_world_3d().direct_space_state
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(pos.x,floor_y+1.8,pos.z),Vector3(pos.x,floor_y-1.8,pos.z),1,[s.visitor.get_rid(),car.get_rid()])
	var hit:=state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<.94 or absf(hit.position.y-floor_y)>.45 or not s.world.valid_visit_position(hit.position):return false
	var shape:=CapsuleShape3D.new();shape.radius=.28;shape.height=1.68
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform.origin=hit.position+Vector3.UP*.88
	q.collision_mask=31;q.exclude=[s.visitor.get_rid()]
	if not state.intersect_shape(q,1).is_empty():return false
	var datum:Vector3=car.get_visual_datum_local_m()
	var h:=Vector3((-.859356 if seat%2==0 else .859356) if seat<2 else (-.851171 if seat%2==0 else .851171),.74539 if seat<2 else .79379,DOOR_Z[seat])
	var path:=PhysicsRayQueryParameters3D.create(car.to_global(datum+h),q.transform.origin,31,[s.visitor.get_rid(),car.get_rid()])
	return state.intersect_ray(path).is_empty()
func obstacle(f:Node3D,at:Vector3,size:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.collision_layer=8;body.collision_mask=0
	var c:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;c.shape=box
	body.add_child(c);f.add_child(body);body.global_position=at
	return body
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:
		printerr("District title did not offer solo play")
		quit(2)
		return
	solo.pressed.emit()
	await process_frame
	await process_frame
	for _i in 1600:
		await physics_frame
		if is_instance_valid(current_scene.session) and not current_scene._loading and is_instance_valid(current_scene.session.fleet) and current_scene.session.fleet.parking_ready:break
	if not is_instance_valid(current_scene.session) or current_scene._loading or not is_instance_valid(current_scene.session.fleet):
		printerr("Staged Solo scene did not become ready")
		quit(2);return
	if current_scene==null or current_scene.get("session")==null:quit(2);return
	var s:CanvasLayer=current_scene.session
	var f:Node3D=s.fleet
	var actor:CharacterBody3D=s.visitor
	var hud:Control=s.visit_controls
	if f==null or f.cars.is_empty():quit(2);return
	var car:RigidBody3D=f.cars[0]
	check(f.parking_ready and f.failures.is_empty() and f.original_roster_intact() and car.model_key=="opel_astra_g" and f.Roster.data.vehicles[0].paint=="gray","original four parking slots intact, front fixture is the revised gray Astra")
	var datum:Vector3=car.get_visual_datum_local_m()
	var original:Transform3D=car.global_transform
	# Reuse existing touch button; a stale prompt must not board another door.
	go(actor,curb(car,0))
	f._update_near(false)
	go(actor,curb(car,3))
	hud._begin_action(&"context",33)
	check(not f.aboard,"stale front-driver tap cannot warp into changed rear door")
	for offset in [Vector3(0,.05,0),Vector3(0,.05,-2.5),Vector3(0,.05,2.6),Vector3(4.,.05,0),Vector3(-1.4,1.8,0)]:
		go(actor,car.to_global(datum+offset));f._update_near(false)
		check(f.selected==null and hud.context_action!=&"district_vehicle_enter","no pickup from cabin/bumper/distant/roof "+str(offset))
	for seat:int in [1,2,3,0]:
		go(actor,curb(car,seat))
		await ticks(2)
		check(f.selected==car and f.selected_seat==seat and hud.context_icon=="vehicle_door" and hud.context_action==&"district_vehicle_enter","correct side/row door prompt "+str(seat))
		hud._begin_action(&"context",23)
		# No yield: actor, seat pose, camera and controls must already be committed.
		check(f.aboard and f.current==car and f.seat_index==seat and f.is_driver()==(seat==0),"owned exact seat immediately "+str(seat))
		check(actor.global_position.distance_to(car.to_global(datum+SEATS[seat]))<.0002,"matches independent authored cushion immediately "+str(seat))
		check(actor.avatar.action_name!="sit_transition" and actor.avatar.active_clip=="sit_chair_idle" and not actor.enabled,"snap pose without entry clip "+str(seat))
		var rig:Skeleton3D=actor.avatar.skeleton
		var hip:Vector3=rig.to_global(rig.get_bone_global_pose(actor.avatar._bones["Pelvis"]).origin)
		var head:Vector3=rig.to_global(rig.get_bone_global_pose(actor.avatar._bones["Head"]).origin)
		var hip_gap:Vector3=car.to_local(hip)-datum-SEATS[seat]
		var head_height:float=(car.to_local(head)-datum).y
		if seat==0:
			check((car.to_local(hip)-datum).distance_to(Vector3(-.36,.466,-.095))<.017,"driver hip sits ahead of the unchanged backrest and below the headrest")
		var rendered:Node3D=car.find_child(["DoorFL","DoorFR","DoorRL","DoorRR"][seat],true,false)
		var panel_bounds:MeshInstance3D=rendered.get_child(0) if rendered!=null else null
		var h:Vector3=car.to_global(datum+Vector3((-1. if seat%2==0 else 1.)*(.859356 if seat<2 else .851171),.74539 if seat<2 else .79379,DOOR_Z[seat]))
		check(panel_bounds!=null and panel_bounds.get_aabb().grow(.003).has_point(panel_bounds.to_local(h)),"tap aligns with correct mounted premium 3D door panel, not prototype")

		check(hip_gap.y>=.02 and hip_gap.y<=.18 and absf(hip_gap.x)<.08 and absf(hip_gap.z)<.12,"visible pelvis rests on exact cushion: "+str(hip_gap))
		check(head_height>1.08 and head_height<1.31,"head remains inside 1.425m Astra roof, not on it: "+str(head_height))
		check(f.camera.current and hud.vehicle_mode and hud.driver_controls==(seat==0),"immediate seat camera/HUD "+str(seat))
		if not f.aboard:continue
		var shown:Dictionary=hud.action_centers()
		check(shown.has(&"exit_vehicle") and shown.has(&"camera"),"passenger/driver can leave and look")
		for action:StringName in DRIVER_ACTIONS:check(shown.has(action)==(seat==0),"correct HUD for %s at seat %d"%[action,seat])
		if seat!=0:
			var frozen:Transform3D=car.global_transform
			var clock_before:float=actor.avatar.animation_clock
			check(car.freeze and not car.is_processing(),"passenger leaves parked chassis dormant")
			hud.keyboard_keys[KEY_W]=true;hud.keyboard_keys[KEY_A]=true;hud.keyboard_keys[KEY_SPACE]=true
			for action:StringName in DRIVER_ACTIONS:
				hud._activate(action)
				hud.action_requested.emit(action)
			check(not hud.reverse_selected and hud.drive_input()==Vector3.ZERO,"HUD/keyboard/direct driver actions refused")
			# Even a forged HUD driver flag must never acquire chassis authority.
			hud.driver_controls=true
			await ticks(18)
			hud.driver_controls=false
			check(car.global_transform.is_equal_approx(frozen) and car.freeze and car._driver==Vector4(0.,1.,0.,0.) and car._parking,"no vehicle input/motion from passenger")
			hud._activate(&"camera");await ticks(2)
			check(f.camera.global_position.distance_to(car.to_global(datum+SEATS[seat]+Vector3(0,.80,-.11)))<.0003,"interior camera belongs to chosen passenger seat")
			check(actor.avatar.action_name!="sit_transition" and actor.avatar.animation_clock==clock_before and not actor.avatar.animator.is_playing(),"passenger static pose does not tick the skeleton or start an entry transition")
		else:
			check(not car.freeze,"driver starts real chassis")
			check(car.driver_range==0,"driver boards in Park")
			hud._activate(&"reverse")
			hud._activate(&"range_d")
			await ticks(2)
			check(car.driver_range==1,"driver selects Drive")
			hud.keyboard_keys[KEY_W]=true
			await ticks(145)
			hud.keyboard_keys.erase(KEY_W);hud.keyboard_keys[KEY_SPACE]=true
			await ticks(120)
			hud.keyboard_keys.erase(KEY_SPACE)
			check(original.origin.distance_to(car.global_position)>.35,"driver actually moves the native chassis")
			check(car.driver_engine_running(),"service braking keeps engine running")
		hud.reset_input()
		var wall:StaticBody3D
		if seat==3:
			wall=obstacle(f,curb(car,seat)+Vector3.UP*.86,Vector3(.7,1.4,.7))
			var other_wall:=obstacle(f,curb(car,seat^1)+Vector3.UP*.86,Vector3(.7,1.4,.7))
			# This dedicated negative now must obstruct all four real doors:
			# the alternate row is legitimately available unless also blocked.
			var front_a:=obstacle(f,curb(car,seat^2)+Vector3.UP*.86,Vector3(.7,1.4,.7))
			var front_b:=obstacle(f,curb(car,seat^3)+Vector3.UP*.86,Vector3(.7,1.4,.7))
			await ticks(3)
			var all_blocked:=true
			for door in 4:
				for nudge:Vector2 in [Vector2.ZERO,Vector2(.25,0),Vector2(.15,-.27),Vector2(.15,.27)]:
					all_blocked=all_blocked and not exit_clear(s,car,door,nudge)
			hud._activate(&"exit_vehicle")
			check(all_blocked and f.aboard and f.seat_index==seat,"all four exits physically blocked: retain passenger, do not warp")
			# Both front alternatives and the original opposite rear become
			# clear together; the preferred opposite rear should still win.
			front_a.queue_free();front_b.queue_free()
			other_wall.queue_free();await ticks(3)
		var near_clear:=false
		var far_clear:=false
		for nudge:Vector2 in [Vector2.ZERO,Vector2(.25,0),Vector2(.15,-.27),Vector2(.15,.27)]:
			near_clear=near_clear or exit_clear(s,car,seat,nudge)
			far_clear=far_clear or exit_clear(s,car,seat^1,nudge)
		var expected_exit:=curb(car,seat if near_clear else seat^1)
		check(near_clear or far_clear,"test fixture supplies a safe way out")
		if seat==3:check(not near_clear and far_clear,"independently witnessed forced opposite-side fallback")
		hud._activate(&"exit_vehicle")
		if wall!=null:wall.queue_free()
		check(not f.aboard and f.seat_index==-1 and not hud.vehicle_mode and car.freeze,"exit/park immediately "+str(seat))
		check(Vector2(actor.global_position.x,actor.global_position.z).distance_to(Vector2(expected_exit.x,expected_exit.z))<.36,"exit on boarded door's side/row %d at %s expected %s opposite %s"%[seat,actor.global_position,expected_exit,curb(car,seat^1)])
		check(actor.enabled and actor.camera.current and actor.avatar.action_name!="sit_transition","on-foot input and camera restored")
		await ticks(2)
	print("YOZGAND_ASTRA_SEATS ",checks-failed,"/",checks)
	current_scene.queue_free();await process_frame;await process_frame
	quit(1 if failed else 0)
