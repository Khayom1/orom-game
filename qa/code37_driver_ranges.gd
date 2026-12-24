extends SceneTree
var bad:=0
var checks:=0
func ck(ok:bool,why:String)->bool:
	checks+=1
	if not ok:bad+=1
	print("GEAR37_","PASS " if ok else "FAIL ",why)
	return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func tap(ctr:Control,action:StringName)->bool:
	var centers:Dictionary=ctr.action_centers()
	if not centers.has(action):return false
	for down:bool in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=5;e.position=ctr.get_global_transform_with_canvas()*Vector2(centers[action]);e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	return true
func shift(c:Control,action:StringName)->bool:
	if not await tap(c,&"reverse"):return false
	return await tap(c,action)
func pin(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func _initialize()->void:run.call_deferred()
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(5)
	var g:=current_scene
	var solo:Button=g.find_child("SoloButton",true,false)
	solo.pressed.emit()
	for i in 2500:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and is_instance_valid(g.session.fleet) and g.session.fleet.parking_ready and is_instance_valid(g.session.fleet.panj_bmw):break
	if not ck(is_instance_valid(g.session) and is_instance_valid(g.session.fleet) and is_instance_valid(g.session.fleet.panj_bmw),"real Panj loaded"):quit(1);return
	var s:CanvasLayer=g.session;var f:Node3D=s.fleet;var c:Control=s.visit_controls
	var spawn:Vector3=s.visitor.global_position;var cars:=0
	for car:RigidBody3D in f.cars:
		if car.global_position.distance_to(spawn)>15.:continue
		cars+=1
		var id:String=car.model_key
		var door:Vector3=f.door_position(car,0)
		s.visitor.global_position=Vector3(door.x,s.world.visit_floor_at(door.x,door.z)+.065,door.z)
		s.visitor.last_safe_position=s.visitor.global_position;s.visitor.reset_motion();await ticks(12)
		await tap(c,&"context");await ticks(100)
		if not ck(f.is_driver() and car==f.current and car.driver_range==0 and c.selected_range==0,id+" enters in P"):continue
		if id=="bmw_m5_cs":ck(car._art.bmw_cluster.gear==-2,"BMW gauge displays Park")
		var on_ink:Color=c.driver_icon_ink(true);var off_ink:Color=c.driver_icon_ink(false)
		ck(on_ink==Color.WHITE and maxf(off_ink.r,maxf(off_ink.g,off_ink.b))<.13,id+" white ON, near-black OFF")
		ck(c.beam_mode==int(car.get_meta(&"beam_mode",0)),id+" actual beam state shown on board")
		for beam in 3:
			var expected: int=(int(car.get_meta(&"beam_mode",0))+1)%3
			await tap(c,&"lights");await ticks(3)
			ck(c.beam_mode==expected and int(car.get_meta(&"beam_mode",0))==expected,id+" actual and HUD beams synchronized at "+str(expected))
		var at:=pin(car.global_position)
		c.keyboard_keys[KEY_W]=true;await ticks(120);c.keyboard_keys.erase(KEY_W)
		ck(at.distance_to(pin(car.global_position))<.025,id+" holds under gas in P; drift="+str(at.distance_to(pin(car.global_position))))
		ck(c.action_centers().has(&"reverse") and not c.action_centers().has(&"range_p") and not c.action_centers().has(&"range_d"),id+" just current letter shown")
		await tap(c,&"reverse")
		var pop:Dictionary=c.action_centers()
		ck(pop.has(&"range_p") and pop.has(&"range_d") and pop.has(&"range_n") and pop.has(&"range_r") and pop[&"range_p"].y<pop[&"range_d"].y and pop[&"range_d"].y<pop[&"range_n"].y and pop[&"range_n"].y<pop[&"range_r"].y,id+" tap shows compact P D N R in order")
		await tap(c,&"range_d");await ticks(100)
		ck(c.selected_range==1 and not c.range_popup_open and car.driver_range==1 and at.distance_to(pin(car.global_position))<.03,id+" D without throttle holds; drift="+str(at.distance_to(pin(car.global_position))))
		c.keyboard_keys[KEY_W]=true;await ticks(40);c.keyboard_keys.erase(KEY_W)
		ck(car.get_longitudinal_speed_mps()>.3,id+" D + gas moves forward")
		var speed_before:float=car.get_longitudinal_speed_mps()
		await shift(c,&"range_r");await ticks(2)
		ck(c.selected_range==1 and car.driver_range==1 and car.get_longitudinal_speed_mps()>.16,id+" rolling opposite shift rejected; coasts at "+str(speed_before))
		await shift(c,&"range_n");await ticks(3)
		ck(car.driver_range==2 and c.selected_range==2 and not car._auto_hold and absf(car.observed().applied_total_wheel_nm)<.001 and car.get_longitudinal_speed_mps()>.12,id+" N disengages at speed and coasts without automatic braking")
		c.keyboard_keys[KEY_SPACE]=true;await ticks(130);c.keyboard_keys.erase(KEY_SPACE);await ticks(10)
		await shift(c,&"range_r");await ticks(30);at=pin(car.global_position);await ticks(120)
		ck(c.selected_range==-1 and car.driver_range==-1 and at.distance_to(pin(car.global_position))<.025,id+" R without gas holds; drift="+str(at.distance_to(pin(car.global_position))))
		c.keyboard_keys[KEY_W]=true;await ticks(55);c.keyboard_keys.erase(KEY_W)
		ck(car.get_longitudinal_speed_mps()<-.15,id+" R + gas drives backward")
		await shift(c,&"range_p");await ticks(2)
		ck(c.selected_range==-1 and car.driver_range==-1,id+" Park rejected while reversing")
		c.keyboard_keys[KEY_SPACE]=true;await ticks(140);c.keyboard_keys.erase(KEY_SPACE)
		await shift(c,&"range_p");await ticks(15);at=pin(car.global_position);await ticks(100)
		ck(c.selected_range==0 and car.driver_range==0 and at.distance_to(pin(car.global_position))<.025,id+" safely parks again")
		ck(await tap(c,&"engine_power"),id+" engine icon accessible")
		await ticks(30)
		ck(not car.ignition_requested and not car.observed().engine_running and not c.engine_requested and not c.engine_live,id+" genuine ignition stop + dark engine icon")
		await shift(c,&"range_d")
		c.keyboard_keys[KEY_W]=true;await ticks(100);c.keyboard_keys.erase(KEY_W)
		ck(absf(car.get_longitudinal_speed_mps())<.08 and not car.observed().engine_running,id+" off cannot drive")
		await shift(c,&"range_p")
		await tap(c,&"engine_power");await ticks(150)
		ck(car.observed().engine_running and car.ignition_requested and c.engine_requested and c.engine_live,id+" genuine ignition restart + white engine icon")
		c._activate(&"exit_vehicle");await ticks(12)
		ck(not f.aboard and not c.range_selector_active,id+" exits normally")
	ck(cars==3,"three separate drivable car models")
	print("GEAR37_DONE ",checks-bad,"/",checks);quit(1 if bad else 0)
