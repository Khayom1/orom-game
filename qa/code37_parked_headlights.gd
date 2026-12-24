extends SceneTree
## Native title, door, actual driver-control light button and exit. Does not
## establish Galaxy GPU timing or photometric compliance of a real headlamp.
const Net:=preload("res://game/yozgand/district_lan.gd")
var total:=0
var fails:=0
func ck(value:bool,what:String)->void:
	total+=1
	if not value:fails+=1
	print("PARKED37 ", "PASS " if value else "FAIL ",what)
func ticks(count:int)->void:
	for _i in count:await physics_frame
func touch(p:Vector2,down:bool)->void:
	var e:=InputEventScreenTouch.new();e.index=18;e.position=root.get_final_transform()*p;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
	await ticks(3)
func tap(p:Vector2)->void:
	await touch(p,true);await touch(p,false)
func contains_point(spot:SpotLight3D,p:Vector3)->bool:
	var rel:=spot.to_local(p)
	return spot.is_visible_in_tree() and rel.length()<spot.spot_range and Vector3.FORWARD.angle_to(rel)<deg_to_rad(spot.spot_angle)
func enter(f:Node3D,c:Control,a:CharacterBody3D,car:RigidBody3D)->bool:
	var at:Vector3=f.door_position(car,0)
	a.global_position=at+Vector3.UP*.04
	a.last_safe_position=a.global_position
	a.velocity=Vector3.ZERO
	await ticks(10)
	if c.context_action!=&"district_vehicle_enter":return false
	await tap(c.action_centers()[&"context"]);await ticks(10)
	return f.is_driver() and f.current==car
func _initialize()->void:run.call_deferred()
func run()->void:
	for active:bool in [false,true]:
		for engine:bool in [false,true]:
			for mode:int in [0,1,2]:
				for braking:bool in [false,true]:
					var flags:=Net.car_flags({"active":active,"engine":engine,"beam_mode":mode,"braking":braking})
					ck(Net.valid_car_flags(flags,true) and Net.valid_car_flags(Net.legacy_car_flags(flags),false),"new state preserves valid legacy car transform")
					ck(((flags&8)!=0)==(mode==2) and ((flags&4)!=0)==(mode!=0) and ((flags&16)!=0)==(active and braking),"distinct beam and stop modes incl parked")
	ck(not Net.valid_car_flags(8,true) and not Net.valid_car_flags(16,true) and not Net.valid_car_flags(32,true),"reject inconsistent/unknown flags")
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(8)
	var g:=current_scene
	var solo:=g.find_child("SoloButton",true,false) as Button
	if solo==null:quit(3);return
	await tap(solo.get_global_rect().get_center())
	for i in 3500:
		if is_instance_valid(g.session) and g.mount_stage=="ready" and g.session.fleet.parking_ready and is_instance_valid(g.session.fleet.panj_bmw):break
		await physics_frame
	if not is_instance_valid(g.session) or not is_instance_valid(g.session.fleet.panj_bmw):ck(false,"Panj mount including actual BMW");quit(3);return
	var f:Node3D=g.session.fleet
	var c:Control=g.session.visit_controls
	var a:CharacterBody3D=g.session.visitor
	var trio:Array=[f.cars[1],f.cars[3],f.panj_bmw]
	for car:RigidBody3D in trio:
		ck(car.get_node_or_null("DistrictBeamLeft")==null and car.get_node_or_null("DistrictBeamRight")==null,"unselected lamps consume no light allocation")
	var parked_modes:Array[int]=[]
	for car:RigidBody3D in trio:
		var name0:String=car.model_key
		ck(await enter(f,c,a,car),"real driver door "+name0)
		if not f.is_driver():quit(4);return
		var actions:Dictionary=c.action_centers()
		var datum:Vector3=car.get_visual_datum_local_m()
		var target_near:Vector3=car.to_global(datum+Vector3(0.,.01,-11.))
		var target_far:Vector3=car.to_global(datum+Vector3(0.,.01,-54.))
		for mode:int in [1,2]:
			await tap(actions[&"lights"]);await ticks(4)
			var left:=car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
			var right:=car.get_node_or_null("DistrictBeamRight") as SpotLight3D
			ck(left!=null and right!=null and int(car.get_meta(&"beam_mode",0))==mode and int(car._art.get("beam_level",0))==mode and c.beam_mode==mode,"paired optics + actual HUD switch state "+name0)
			if left==null or right==null:quit(5);return
			ck(left.position.x<-.45 and right.position.x>.45 and absf(left.position.x+right.position.x)<.001,"real mount separation "+name0)
			ck(contains_point(left,target_near) and contains_point(right,target_near) and contains_point(left,target_far)==(mode==2) and contains_point(right,target_far)==(mode==2),"two real cones, high extends beyond 52m")
			ck(left.spot_angle+rad_to_deg(left.rotation.x)<2.0 and right.spot_angle+rad_to_deg(right.rotation.x)<2.0 if mode==1 else left.spot_range>75.,"near beam aimed below horizon; far beam longer")
			ck(not left.shadow_enabled and not right.shadow_enabled,"no duplicate per-lamp shadow atlas work")
			# Service lamps must coexist with selected running lamps.
			await touch(actions[&"brake"],true)
			ck(bool(car._art.get("service_braking",false)) and int(car._art.get("beam_level",0))==mode,"actual brake pedal and running beams coexist")
			await touch(actions[&"brake"],false)
		# Leave Opel on low beam and two others high; check all remain lit
		# after loading/unloading their visual tier and boarding another car.
		if car==trio[0]:
			await tap(actions[&"lights"]);await tap(actions[&"lights"])
		var saved:int=car.get_meta(&"beam_mode",0)
		parked_modes.append(saved)
		var left_id:int=car.get_node("DistrictBeamLeft").get_instance_id()
		# P is selected on real entry in the new range controls. Power switch
		# is the driver's own START/STOP; the lamps remain a separate switch.
		if actions.has(&"engine_power"):
			await tap(actions[&"engine_power"]);await ticks(15)
			ck(not bool(car.ignition_requested) and car.get_meta(&"beam_mode",0)==saved and car.get_node("DistrictBeamLeft").visible,"P engine off does not cancel selected lights")
			await tap(actions[&"engine_power"]);await ticks(15)
			ck(bool(car.ignition_requested) and car.get_meta(&"beam_mode",0)==saved and car.get_node("DistrictBeamRight").visible,"P engine restart does not cancel selected lights")
		await tap(actions[&"exit_vehicle"]);await ticks(10)
		ck(not f.aboard and car.freeze and not car.get_meta(&"service_stops_lit",false),"exit parks vehicle, releases only stop lights")
		ck(car.get_meta(&"beam_mode",0)==saved and car.get_node("DistrictBeamLeft").visible and car.get_node("DistrictBeamRight").visible,"both beams survive exit "+name0)
		for far:bool in [true,false]:
			car.far_visual(far)
			ck(car._art.get("beam_level",0)==saved and car.get_node("DistrictBeamLeft").get_instance_id()==left_id,"same light pair and body material state through visual tier")
	for i in 3:
		ck(trio[i].get_meta(&"beam_mode",0)==parked_modes[i],"each parked car stores its own switch")
		var car:RigidBody3D=trio[i]
		ck(await enter(f,c,a,car),"reenter still-illuminated car")
		if not f.is_driver():quit(6);return
		ck(c.beam_mode==parked_modes[i],"reboarding shows original low/high HUD mode")
		for _j in 3-parked_modes[i]:await tap(c.action_centers()[&"lights"])
		ck(c.beam_mode==0 and car.get_meta(&"beam_mode",0)==0 and not car.get_node("DistrictBeamLeft").visible and not car.get_node("DistrictBeamRight").visible,"existing switch can turn off both lamps; no extra button")
		await tap(c.action_centers()[&"exit_vehicle"]);await ticks(8)
	print("PARKED37 ",total-fails,"/",total)
	quit(1 if fails else 0)
