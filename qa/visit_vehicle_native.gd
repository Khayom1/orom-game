extends SceneTree
## Actual menu, world and stock car. QA tests alone synthesize button and touch
## events; traversal uses only accelerator/brake state and analog steering.
var game:Node3D
var v:CanvasLayer
var error_count:=0
var checks:=0
var result:Dictionary={}
const SAVE="user://visit-vehicle-isolation-sentinel.txt"
const TOKEN="visit-vehicle control checkpoint\n"
func check(name:String, ok:bool)->void:
	checks+=1
	if not ok:error_count+=1
	print("PASS " if ok else "FAIL ",name)
func ticks(n:int)->void:
	for i in n:await physics_frame
func _initialize()->void:run.call_deferred()
func key(target:Viewport, code:Key, pressed:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=pressed
	target.push_input(e,true)
func touch(target:Viewport,slot:int,at:Vector2,pressed:bool)->void:
	var e:=InputEventScreenTouch.new();e.index=slot;e.position=at;e.pressed=pressed
	target.push_input(e,true)
func drag(target:Viewport,slot:int,at:Vector2)->void:
	var e:=InputEventScreenDrag.new();e.index=slot;e.position=at
	target.push_input(e,true)
func mouse(target:Viewport,at:Vector2,pressed:bool)->void:
	var e:=InputEventMouseButton.new();e.position=at;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=pressed
	if target==root:
		Input.parse_input_event(e);Input.flush_buffered_events()
	else:target.push_input(e,true)
func output()->void:
	result.ok=error_count==0;result.checks=checks;result.failures=error_count
	var f:=FileAccess.open("user://visit-vehicle-qa.json",FileAccess.WRITE);f.store_string(JSON.stringify(result,"  ")+"\n");f.close()
	print("OROM_VEHICLE_VISIT_QA ",JSON.stringify(result));quit(0 if error_count==0 else 1)
func wait_drive()->bool:
	for i in 3600:
		if v.active() and is_instance_valid(v.visit_drive) and v.visit_drive.aboard:return true
		if not v.active():OS.delay_msec(8)
		await physics_frame
	return false
func run()->void:
	root.size=Vector2i(1280,720)
	var body:Variant=ResourceLoader.load("res://game/main.tscn")
	if body==null:check("main scene loaded",false);output();return
	game=body.instantiate();game.inspection=true;root.add_child(game)
	await ticks(15)
	v=game.yozgand_visit
	var f:=FileAccess.open(SAVE,FileAccess.WRITE);f.store_string(TOKEN);f.close()
	game.world_save.path=SAVE
	check("no real user checkpoint touched",not game.world_save.enabled and game.world_save.path==SAVE)
	check("secondary opt-in in native settings",v.drive_button.name=="PanjDriveVisit" and not v.active())
	var main_actor:CharacterBody3D=game.player
	var main_car:RigidBody3D=game.products.fleet[0]
	var main_camera:Camera3D=game.camera
	var pos:=main_actor.position;var saves:int=game.world_save.saves
	game._toggle_settings()
	game.products.lan.state="hosting"
	v.drive_button.pressed.emit()
	check("LAN host blocked before scene load",not v.busy and not v.active())
	game.products.lan.state="offline"
	game.world_save._pending={"state":"test"}
	v.drive_button.pressed.emit()
	check("pending restore blocked",not v.busy and not v.active())
	game.world_save._pending.clear()
	game.device_benchmark.recording=true
	v.drive_button.pressed.emit()
	check("benchmark blocks opt-in",not v.busy and not v.active())
	game.device_benchmark.recording=false
	await ticks(3)
	var at:Vector2=v.drive_button.get_global_rect().get_center()
	mouse(root,at,true);await process_frame;mouse(root,at,false);await process_frame
	if not v.busy and not v.active():
		# Proceed to check native pressed signal if the headless GUI had no focus.
		# Honest separate check; downstream shell must not call this a GUI pass.
		check("mouse reaches native vehicle settings button",false)
		v.drive_button.pressed.emit()
	else:check("mouse reaches native vehicle settings button",true)
	var entered:=await wait_drive()
	check("native district opens stock driver's seat",entered)
	if not entered:
		var stage:int=v.visit_drive._phase if is_instance_valid(v.visit_drive) else -11
		check("entry stage "+str(stage)+" notice "+v.notice.text,false)
		output();return
	var driver:Node=v.visit_drive
	var car:RigidBody3D=driver.car
	var controls:Control=v.visit_controls
	var private_view:SubViewport=v.viewport
	var native_actor:CharacterBody3D=v.visitor
	var initial_station:float=driver.initial_station
	var main_clock:float=game.clock_seconds
	var main_car_at:=main_car.global_transform
	var start_car:=car.global_position
	var pos0:Vector3
	check("car is stock chassis mesh and occupied by only private actor",car.art!=null and car.seat_of(native_actor)==0 and car!=main_car)
	check("private car is hidden from main global vehicle catalog",not car.is_in_group("orom_vehicle") and main_car.is_in_group("orom_vehicle"))
	check("driver, car, chase camera share private physics world",native_actor.get_world_3d()==car.get_world_3d() and car.get_world_3d()!=main_actor.get_world_3d() and private_view.get_camera_3d()==driver.camera)
	await ticks(14)
	check("seated walking capsule cannot collide",native_actor.collision_shape.disabled and not native_actor.enabled and controls.vehicle_mode and controls.driver_controls)
	check("private driver does not alter main scene or car occupant",game.process_mode==Node.PROCESS_MODE_DISABLED and not game.visible and main_car.seat_of(main_actor)==-1)
	key(private_view,KEY_C,true);key(private_view,KEY_C,false);await ticks(3)
	check("C changes to stable interior camera",driver.interior and absf(driver.camera.fov-78.0)<.1)
	var light_button:Vector2=controls.action_centers()[&"lights"]
	touch(private_view,70,light_button,true);touch(private_view,70,light_button,false);await ticks(4)
	check("touch headlights operate actual stock lamp nodes",car.lights_on and car.headlights.any(func(light):return light.visible))
	var throttle:Vector2=controls.action_centers()[&"accelerate"]
	var brake:Vector2=controls.action_centers()[&"brake"]
	var exit_pos:Vector2=controls.action_centers()[&"exit_vehicle"]
	var reverse:Vector2=controls.action_centers()[&"reverse"]
	var district:Dictionary=v.world.counts
	var courts:Dictionary=district.get("street_courts",{})
	check("clearance only 8 proxies with streets courts, families, civic preserved",district.route_fitted_exterior_proxies==8 and district.source_footprints==305 and district.family_interiors==20 and district.public_sites==8 and courts.get("sites",0)>0 and courts.get("collision_shapes_added",-1)==0)
	var sky:Node=v.layer_ui.get_node_or_null("DistrictLightingPreview")
	check("private driver suppresses walking torch without removing atmosphere",is_instance_valid(sky) and is_instance_valid(sky.get("atmosphere")) and sky.torch_button.disabled and not sky.torch.visible)
	result.combined={"art_baseline":"6a2cfdaf547702d1326ca84e9d5bbdb3a91e43fd","clearance_proxies":district.route_fitted_exterior_proxies,"street_courts":courts}
	var full:bool="--full" in OS.get_cmdline_user_args()
	if "--sweep" in OS.get_cmdline_user_args():
		await sweep_swath(car)
	elif full:
		await long_route(driver,controls,car)
	else:
		touch(private_view,30,throttle,true);await ticks(63);touch(private_view,30,throttle,false)
		check("touch accelerator moves native car forward",car.global_position.distance_to(start_car)>.65 and car.speed_mps>.60)
		check("vehicle updates private streaming focus",v._last_focus.distance_to(car.global_position)<8.3)
		touch(private_view,31,exit_pos,true);touch(private_view,31,exit_pos,false);await ticks(3)
		check("exit refused while moving",driver.aboard)
		touch(private_view,32,throttle,true);await ticks(3)
		v._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);await ticks(4)
		check("focus loss clears throttle and engages brake",car.throttle==0.0 and car.brake_input>.95 and controls.action_fingers.is_empty())
		v._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		touch(private_view,32,throttle,false)
		touch(private_view,28,brake,true);await ticks(100);touch(private_view,28,brake,false)
		check("touch brake stops stock body",car.movement_speed()<.55)
		pos0=car.global_position
		touch(private_view,33,reverse,true);touch(private_view,33,reverse,false)
		touch(private_view,34,throttle,true);await ticks(26);touch(private_view,34,throttle,false)
		check("touch reverse selects real reverse",controls.reverse_selected and car.speed_mps<-.12 and pos0.distance_to(car.global_position)>.02)
		touch(private_view,28,brake,true);await ticks(74);touch(private_view,28,brake,false)
		touch(private_view,37,exit_pos,true);touch(private_view,37,exit_pos,false);await ticks(12)
		check("safe exit restores collider, ordinary avatar and own camera",not driver.aboard and native_actor.enabled and not native_actor.collision_shape.disabled and native_actor.is_on_floor() and private_view.get_camera_3d()==native_actor.camera and car.seat_of(native_actor)==-1)
		await ticks(3)
		check("empty car remains parked after safe exit",car.freeze and car.movement_speed()<.04)
		check("exit leaves actor near a real door",car.global_position.distance_to(native_actor.global_position)>1.4 and car.global_position.distance_to(native_actor.global_position)<4.2)
		var enter_at:Vector2=controls.action_centers()[&"context"]
		print("REBOARD_CONTEXT ",controls.context_action," dist=",native_actor.global_position.distance_to(car.get_seat_position(0))," speed=",car.movement_speed()," touch_hit=",controls._action_at(enter_at))
		check("nearby driver seat is recognized in walking context",controls.context_action==&"vehicle_enter")
		touch(private_view,30,enter_at,true);touch(private_view,30,enter_at,false);await ticks(4)
		check("touch reboards same driver seat after walking mode",driver.aboard and car.seat_of(native_actor)==0 and not car.freeze)
		print("REBOARD_STATE aboard=",driver.aboard," distance=",native_actor.global_position.distance_to(car.get_seat_position(0))," request=",driver._request," speed=",car.movement_speed())
	check("main player, parked old car, clock and checkpoint untouched while in visit",main_actor.position==pos and main_car.global_transform.is_equal_approx(main_car_at) and game.clock_seconds==main_clock and game.world_save.saves==saves and FileAccess.get_file_as_string(SAVE)==TOKEN)
	var weak: WeakRef = weakref(car)
	v.back_button.pressed.emit();await ticks(4)
	check("return restores live main world/client and frees temporary car",not v.active() and weak.get_ref()==null and game.process_mode!=Node.PROCESS_MODE_DISABLED and game.visible and game.camera==main_camera)
	check("return did not write or replace checkpoint",game.world_save.saves==saves and FileAccess.get_file_as_string(SAVE)==TOKEN)
	result.initial_station=initial_station;result.baseline="6a2cfdaf547702d1326ca84e9d5bbdb3a91e43fd";result.scope="Stock OROM settings, private real-world visit, stock Sarband. Main-world safe test uses non-save sentinel and inspection mode. Headless not a handset capture."
	output()
func long_route(driver:Node, controls:Control, car:RigidBody3D)->void:
	var r:Node3D=v.world.corridor
	var s:float=driver.initial_station;var old_s=s
	var driven:=0.;var max_lateral:=0.;var grounded:=0;var wheels4:=0;var move_ticks:=0;var hydrated:=0;var max_jump:=0.;var reason:=""
	var old:Vector3=car.global_position
	var start:=s
	for i in 60000:
		var p:=Vector2(car.global_position.x,car.global_position.z)
		var nearest:Vector3=r.nearest(p)
		if not nearest.is_finite() or absf(nearest.x-s)>40.:reason="could not localize car continuously";break
		s=maxf(s-1.,nearest.x)
		if s>=r.length_m-4.:break
		var speed:=absf(float(car.speed_mps))
		var guide:=minf(r.length_m-2.65,s+4.3+minf(speed,8.)*.30)
		var p2:Vector3=r.point_at(guide)
		var tangent:Vector3=r.point_at(guide+1.5)-r.point_at(guide-1.5)
		var right:=Vector3(-tangent.z,0.,tangent.x).normalized()
		# Drive within the right lane. The satellite-derived shed at station
		# 69m has a wall only ~0.26m from the unshifted OSM centerline.
		var lane:=1.10
		if guide<93.:lane=lerpf(lane,1.62,smoothstep(40.,65.,guide)*(1.-smoothstep(79.,93.,guide)))
		if guide>r.length_m-16.:lane*=1.-smoothstep(r.length_m-16.,r.length_m-5.,guide)
		p2+=right*lane
		var local:=car.to_local(p2)
		var angle:=atan2(local.x,-local.z)
		var steer:=clampf(angle*1.75,-1.,1.)
		var goal:=lerpf(9.,3.,smoothstep(.12,.78,absf(angle)))
		if s<640. or s>r.length_m-980.:goal=minf(6.,goal)
		if s>r.length_m-18.:goal=minf(3.,goal)
		# Write the stock touch-state inputs, not body velocities or transforms.
		controls.move_vector=Vector2(steer,0.)
		if car.speed_mps<goal-.08:controls.action_fingers[71]=&"accelerate"
		else:controls.action_fingers.erase(71)
		if car.speed_mps>goal+.55:controls.action_fingers[72]=&"brake"
		else:controls.action_fingers.erase(72)
		await physics_frame;move_ticks+=1
		var n:int=car.wheel_contacts.count(true)
		if n>0:grounded+=1
		if n==4:wheels4+=1
		var dx:=Vector2(old.x,old.z).distance_to(Vector2(car.position.x,car.position.z))
		driven+=dx;max_jump=maxf(max_jump,dx);old=car.position
		max_lateral=maxf(max_lateral,nearest.z)
		hydrated=maxi(hydrated,r.fields.size())
		if i%650==649:
			print("VEHICLE_ROUTE_STATION ",s," tick ",move_ticks," car ",car.global_position)
			if s-old_s<2.:
				reason="stalled"
				_obstruction(car)
				break
			old_s=s
		if nearest.z>14. or absf(car.rotation.z)>1.2:reason="departed or rollover";break
	controls.reset_input()
	result.route={"start_station_m":start,"end_station_m":s,"distance_m":driven,"max_lateral_m":max_lateral,"maximum_horizontal_tick_m":max_jump,"grounded":grounded,"four_wheels":wheels4,"ticks":move_ticks,"max_loaded_fields":hydrated,"reason":reason,"no_test_transform_writes":true}
	check("native full trip reaches Panj without repositioning",s>=r.length_m-4. and max_jump<.9 and grounded>=move_ticks-4 and max_lateral<9.0)

func _obstruction(car:RigidBody3D)->void:
	var vs:=car.get_world_3d().direct_space_state
	var query:=PhysicsShapeQueryParameters3D.new();var box:=BoxShape3D.new();box.size=Vector3(2.5,1.6,2.0)
	query.shape=box;query.transform=Transform3D(car.global_basis,car.to_global(Vector3(0,.36,-2.64)));query.collision_mask=1|2|4|8|16
	query.exclude=[car.get_rid(),v.visitor.get_rid()]
	for door in car.doors:query.exclude.append(door.leaf.get_rid())
	var overlaps:=vs.intersect_shape(query,24)
	var labels:=PackedStringArray()
	for hit in overlaps:
		if is_instance_valid(hit.collider):labels.append(str(hit.collider.get_path()))
	print("DRIVE_OBSTACLE ",labels," at ",car.global_position)
	result["collision_candidates_near_nose"]=labels

func sweep_swath(car:RigidBody3D)->void:
	var r:Node3D=v.world.corridor
	var q:=PhysicsShapeQueryParameters3D.new()
	var shape:=BoxShape3D.new();shape.size=Vector3(2.08,1.32,4.72)
	q.shape=shape;q.collision_mask=1|4|16
	q.exclude=[car.get_rid(),v.visitor.get_rid()]
	for door in car.doors:q.exclude.append(door.leaf.get_rid())
	var space: PhysicsDirectSpaceState3D = v.world.get_world_3d().direct_space_state
	var offsets:=[0.,1.1,1.62,2.15,3.0,4.0,5.0,-1.1,-1.62,-2.15,-3.0,-4.0,-5.0,-6.0,-7.0]
	var R:Dictionary={}
	for s in range(1,531):
		if s%50==1:
			v.world.set_visit_focus(r.point_at(float(s)))
			for i in 2:await physics_frame
		var p:Vector3=r.point_at(float(s))
		var tangent:Vector3=r.point_at(float(s)+2.)-r.point_at(float(s)-2.)
		tangent.y=0.0;var basis:=Basis.looking_at(tangent.normalized())
		var side:Vector3=basis.x
		var stopped:={}
		for off:float in offsets:
			var cx:=p+side*off
			var y:float=v.world.visit_floor_at(cx.x,cx.z)
			if not is_finite(y):y=p.y
			q.transform=Transform3D(basis,Vector3(cx.x,y+.98,cx.z))
			var coll: Array[Dictionary] = space.intersect_shape(q, 5)
			if not coll.is_empty():
				var names:PackedStringArray=[]
				for k in coll:
					if is_instance_valid(k.collider):names.append(str(k.collider.get_path()))
				stopped[str(off)]=names
		if not stopped.is_empty():R[str(s)]=stopped
	var save:=FileAccess.open("user://visit-car-swath.json",FileAccess.WRITE)
	save.store_string(JSON.stringify({"start":1,"end":530,"hull_with_margin_m":[2.08,1.32,4.72],"offsets":offsets,"occupied":R},"  ")+"\n");save.close()
	print("CAR_CLEARANCE_SWEEP ",{"stations":530,"occupied_stations":R.size(),"file":"user://visit-car-swath.json"})
