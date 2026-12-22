extends "res://qa/yozgand_sidearm_touch_test.gd"
## Uses normal title and real district terrain. Initial placement at a mapped
## edge and the final BELOW-floor probe are fixtures; travel/contacts are native.
var actor:CharacterBody3D
var events:Array[Vector3]=[]
func ticks(n:int)->void:
	for _i in n:await physics_frame
func on_step(p:Vector3,_mat:StringName,_strength:float)->void:events.append(p)
func move_key(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func floor_at(x:float,z:float)->Vector3:
	var y:float=s.world.visit_floor_at(x,z)
	return Vector3(x,y+.12,z)
func place(at_pos:Vector3)->void:
	actor.reset_motion();actor.global_position=at_pos;actor.last_safe_position=at_pos
	actor.yaw=0.;s.world.set_visit_focus(at_pos)
	await ticks(34)
func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"real title/normal Solo"):await finish();return
	actor=s.visitor
	actor.stepped.connect(on_step)
	var inside:=floor_at(954.92,-520.);var outside:=floor_at(955.30,-520.)
	if not check(s.world.valid_visit_position(inside) and not s.world.valid_visit_position(outside),"selected authored allowed/forbidden terrain pair"):await finish();return
	await place(floor_at(950.40,-520.))
	var start:=actor.global_position
	if not check(actor.is_on_floor(),"native terrain supports walker before boundary"):await finish();return
	move_key(KEY_D,true)
	var returned:=false;var stale_speed:=0.;var stale_stride:=0.;var stale_coyote:=0.;var event_delta:=0
	for i in 260:
		var prior:Vector3=actor.global_position;var before:=events.size()
		await ticks(1)
		# Actual boundary code raises the body 10 cm over its last grounded
		# point; on ordinary solver motion the feet simply follow the grade.
		if prior.x>954.80 and actor.global_position.y-prior.y>.065 and absf(actor.global_position.x-prior.x)<.02:
			returned=true;stale_speed=actor.locomotion_speed;stale_stride=actor.distance_since_step
			stale_coyote=actor.coyote_time;event_delta=events.size()-before;break
	move_key(KEY_D,false)
	check(returned and actor.global_position.x-start.x>4.,"real ordinary walking reaches the actual Solo boundary")
	check(events.size()>=3,"native dry-walk footsteps happened on real ground before recovery")
	check(returned and stale_speed==0. and stale_stride==0. and stale_coyote==0. and event_delta==0,"a corrected pose neither uses old stride/speed/coyote nor emits a foot contact")
	var count:=events.size();await ticks(34)
	check(actor.is_on_floor() and events.size()==count,"automatic re-seat regains support without false touchdown audio or print")
	# Simulate only a bad below-floor position, as with a broken streamed
	# checkpoint. The production floor provider and recovery logic stay intact.
	var saved:Vector3=actor.last_safe_position
	actor.global_position=Vector3(saved.x,s.world.visit_floor_at(saved.x,saved.z)-19.,saved.z)
	actor.velocity=Vector3(0.,-7.,0.);count=events.size();await ticks(1)
	var response:float=actor.global_position.distance_to(saved)
	check(response<.35 and actor.coyote_time==0. and actor.jump_buffer==0.,"real invalid floor restores last valid terrain without buffered jump grace")
	await ticks(40)
	check(actor.is_on_floor() and events.size()==count and actor.landing_recovery==0.,"re-seating from below the terrain has no phantom landing or fatigue")
	var pre:=int(actor.jump_count);var ordinary:=events.size()
	touch(&"jump");var airborne:=false
	for i in 95:
		await ticks(1);airborne=airborne or not actor.is_on_floor()
	check(airborne and actor.jump_count==pre+1 and actor.is_on_floor() and events.size()==ordinary+1,"fresh deliberate jump after recovery produces one real landing")
	move_key(KEY_A,true);await ticks(70);move_key(KEY_A,false);await ticks(14)
	check(actor.global_position.x<saved.x-1.0 and actor.is_on_floor(),"player remains controllable walking inward")
	print("RECOVERY_METRICS travel_m=",saved.x-start.x," stale_speed=",stale_speed," stale_stride=",stale_stride," stale_coyote=",stale_coyote," event_at_recovery=",event_delta," below_return_error_m=",response)
	print("SOLO_WALK_RECOVERY ",checks-failures,"/",checks)
	await finish()
