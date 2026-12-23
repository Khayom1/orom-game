extends SceneTree
## Stock primary Solo title, authored Panj visitor parking, real HUD entry and
## physical drive. Relocation is only to the Panj entry to avoid a long transit.
const BMW := preload("res://game/yozgand/bmw_m5_cs.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("PARK_BMW_FAIL ",label)
	else:print("PARK_BMW_PASS ",label)
	return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func place(s:CanvasLayer,at:Vector3)->void:
	s.world.set_visit_focus(at)
	var p:=Vector3(at.x,s.world.visit_floor_at(at.x,at.z)+.08,at.z)
	s.visitor.reset_motion()
	s.visitor.global_position=p;s.visitor.last_safe_position=p
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(5)
	var g:=current_scene
	var solo:=g.find_child("SoloButton",true,false) as Button
	if not ck(solo!=null,"actual Solo title"):quit(2);return
	solo.pressed.emit()
	for i in 1500:
		await physics_frame
		if is_instance_valid(g.get("session")) and not g.get("_loading") and g.session.active() and g.session.fleet.parking_ready:break
	var s:CanvasLayer=g.get("session")
	if not ck(is_instance_valid(s) and s.active(),"stock district mounted"):quit(2);return
	var f:Node3D=s.fleet
	if not ck(f.cars.size()==4 and f.failures.is_empty(),"all four original player cars kept, before Panj"):quit(2);return
	var site:Node3D=s.world.panj
	place(s,site.approach_origin+Vector3.UP*.12)
	for i in 1500:
		await physics_frame
		if is_instance_valid(f.panj_bmw):break
	if not ck(site.built and is_instance_valid(f.panj_bmw),"BMW appears in the authored Panj visitor parking"):quit(2);return
	var car:RigidBody3D=f.panj_bmw
	ck(f.cars.size()==5 and car.model_key==BMW.MODEL and car.freeze,"one extra body, existing four unchanged")
	ck(BMW.PARK_SLOTS.any(func(local:Vector3)->bool:
		return site.to_global(local).distance_to(car.global_position)<1.),"BMW is within marked visitor parking")
	for hull:CollisionShape3D in car.find_children("*","CollisionShape3D",true,false):
		var q:=PhysicsShapeQueryParameters3D.new();q.shape=hull.shape;q.transform=hull.global_transform
		q.collision_mask=1|4|8|16;q.exclude=[car.get_rid()]
		ck(s.world.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty(),"not inside a curb, house or other car")
	var old:=car.get_instance_id()
	for seat:int in [1,2,3]:
		place(s,f.door_position(car,seat));await ticks(10)
		if not ck(f.selected==car and f.selected_seat==seat,"correct native passenger door "+str(seat)):quit(2);return
		s.visit_controls._activate(&"context");await ticks(5)
		if not ck(f.aboard and f.current==car and f.seat_index==seat and not s.visit_controls.driver_controls,"correct passenger seat and no driving authority "+str(seat)):quit(2);return
		s.visit_controls._activate(&"exit_vehicle");await ticks(5)
		if not ck(not f.aboard,"safe passenger exit "+str(seat)):quit(2);return
	place(s,f.door_position(car,0));await ticks(10)
	if not ck(f.selected==car and f.selected_seat==0 and s.visit_controls.context_action==&"district_vehicle_enter","real driver button at BMW door"):quit(2);return
	s.visit_controls._activate(&"context")
	await ticks(10)
	if not ck(f.aboard and f.current==car and f.is_driver() and s.visit_controls.driver_controls,"real driver attached"):quit(2);return
	s.visit_controls.keyboard_keys[KEY_W]=true;await ticks(55);s.visit_controls.keyboard_keys.erase(KEY_W)
	ck(car.observed().contact_count>=3 and car.get_longitudinal_speed_mps()>0.25,"real Panj support and throttle response")
	s.visit_controls.keyboard_keys[KEY_SPACE]=true;await ticks(130);s.visit_controls.keyboard_keys.erase(KEY_SPACE)
	ck(absf(car.get_longitudinal_speed_mps())<.70,"actual Panj braking")
	s.visit_controls._activate(&"exit_vehicle");await ticks(10)
	ck(not f.aboard,"actual safe BMW exit")
	ck(f.panj_bmw.get_instance_id()==old,"same actor retained; not re-spawned")
	print("PANJ_BMW_STOCK ",checks-failures,"/",checks)
	quit(1 if failures else 0)
