extends SceneTree
## Two stock native clients (v9+), shared scratch evidence folder, isolated XDG.
## Launch one with -- host EVIDENCE_DIR and one with -- guest EVIDENCE_DIR.
## Optional --assert-old-overlap reproduces the exact v9 pre-fix failure.
## All fixtures start on clear ground; ordinary input and real snapshots only.
var role: String
var directory:String
var game:Node3D
var s:CanvasLayer
var actor:CharacterBody3D
var map:Node3D
var controls:Control
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func phys(n:int)->void:
	for i in n:await physics_frame
func sleep_real(seconds:float)->void:await create_timer(seconds,true,false,true).timeout
func wait_for(p:Callable,sec:float)->bool:
	var until:=Time.get_ticks_msec()+roundi(sec*1000.)
	while not bool(p.call()) and Time.get_ticks_msec()<until:await sleep_real(.04)
	return bool(p.call())
func check(v:bool,why:String)->bool:
	checks+=1
	if not v:failures+=1
	print("PASS " if v else "FAIL ",role," ",why)
	return v
func mark(key:String,value:Variant)->void:
	var p:=directory.path_join(key)
	var f:=FileAccess.open(p+".pending",FileAccess.WRITE)
	if f==null:return
	f.store_string(JSON.stringify(value));f.close()
	DirAccess.rename_absolute(p+".pending",p)
func seen(key:String)->bool:return FileAccess.file_exists(directory.path_join(key))
func button(n:String)->Button:return game.menu.find_child(n,true,false) as Button
func tap(n:String)->bool:
	await frames(2)
	var b:=button(n)
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var p:=root.get_final_transform()*b.get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=p;e.index=0;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await frames(2)
	return true
func grounded(p:Vector3)->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*1.8,p-Vector3.UP*2.0,1,[actor.get_rid()])
	return actor.get_world_3d().direct_space_state.intersect_ray(q)
func capsule_fit(world:Vector3)->bool:
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=actor.collision_shape.shape
	q.transform.origin=world+Vector3.UP*(float(q.shape.height)*.5+.045)
	q.collision_mask=actor.collision_mask;q.exclude=[actor.get_rid()]
	return actor.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()
func touch_on(at:Vector2,id:int,on:bool)->void:
	var e:=InputEventScreenTouch.new()
	e.position=root.get_final_transform()*at;e.index=id;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func p3(a:Array)->Vector3:return Vector3(float(a[0]),float(a[1]),float(a[2]))
func planar(p:Vector3)->Vector3:return p.slide(Vector3.UP)
func control_press(name:StringName,id:int,on:bool)->bool:
	var q:Dictionary=controls.action_centers()
	if not q.has(name):return false
	touch_on(q[name],id,on)
	return true
func control_tap(name:StringName)->bool:
	if not control_press(name,64,true):return false
	await phys(2)
	control_press(name,64,false);await phys(2)
	return true
func stage_legal(p:Vector3)->bool:
	map.set_visit_focus.call_deferred(p);await phys(9)
	var h:=grounded(p)
	if h.is_empty() or not capsule_fit(h.position):return false
	actor.reset_motion();actor.global_position=h.position+Vector3.UP*.05;actor.last_safe_position=actor.global_position;await phys(22)
	return actor.is_on_floor()
func inside_native_car(car:RigidBody3D,depth:float)->Array:
	var capsule:=CapsuleShape3D.new()
	var actual:=actor.collision_shape.shape as CapsuleShape3D
	capsule.radius=actual.radius-depth
	capsule.height=actual.height-depth*2.
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule
	q.transform=actor.collision_shape.global_transform;q.collision_mask=16;q.exclude=[actor.get_rid()]
	return actor.get_world_3d().direct_space_state.intersect_shape(q,16).filter(func(hit)->bool:return hit.collider==car)
func pilot()->void:
	var f:Node3D=s.fleet
	var car:RigidBody3D=f.cars[0]
	var origin:=car.global_position
	var dir:=planar(-car.global_basis.z).normalized()
	var target:=origin+dir*6.4
	mark("road-plan.json",{"origin":[origin.x,origin.y,origin.z],"target":[target.x,target.y,target.z],"forward":[dir.x,dir.y,dir.z]})
	if not check(await stage_legal(f.door_position(car,0)),"valid outside board position; preparation only"):return
	if not check(await control_tap(&"context") and f.current==car and f.is_driver(),"Host enters his actual stock driver door by touch"):return
	if not check(await wait_for(func()->bool:return seen("guest-ready.json"),50.),"Guest reached legal opposite replica route on foot"):return
	mark("drive-begin.json",true)
	var gas_on:=false;var brake_on:=false;var steps:=0;var supported:=0;var vmax:=0.0
	for i in 1300:
		var station:float=(car.global_position-origin).dot(dir)
		var v:=planar(car.linear_velocity).length()
		if station>=9.6:break
		var gas_want:=v<3.10
		var brake_want:=v>3.45
		if gas_want!=gas_on:gas_on=control_press(&"accelerate",65,gas_want) and gas_want
		if brake_want!=brake_on:brake_on=control_press(&"brake",66,brake_want) and brake_want
		vmax=maxf(vmax,v); steps+=1;supported+=int(car.observed().contact_count>=3)
		await physics_frame
	if gas_on:control_press(&"accelerate",65,false)
	control_press(&"brake",66,true);await phys(100);control_press(&"brake",66,false)
	var length:float=(car.global_position-origin).dot(dir)
	print("C9_AUTHORITATIVE_DRIVE ",JSON.stringify({"m":length,"maximum_mps":vmax,"grounded":supported,"frames":steps,"position":str(car.global_position),"sent_motion":game.lan.received_snapshots}))
	mark("drive-done.json",{"travel_m":length,"peak_mps":vmax,"supported_frames":supported,"final_at":[car.global_position.x,car.global_position.y,car.global_position.z]})
	check(length>8.8 and vmax>2.5 and supported>.97*steps,"actual authoritative vehicle moves past the marked normal road point")
	await wait_for(func()->bool:return seen("guest-trace.json"),24.)
func observe_guest()->void:
	if not check(await wait_for(func()->bool:return seen("road-plan.json"),34.),"Host provided exact real stock starting bearing/road point"):return
	var plan:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("road-plan.json")))
	var target:=p3(plan.target);var dir:=p3(plan.forward)
	var proxy:RigidBody3D=s.fleet.cars[0]
	var side:=Vector3(-dir.z,0.,dir.x)
	var floor:=grounded(target)
	if not check(not floor.is_empty() and capsule_fit(floor.position),"target supported, initially clear of all real solids"):return
	var stage:=target+side*2.6
	if not check(await stage_legal(stage),"Guest fixture is legal clear roadside outside, not in target/obstacle"):return
	var start:=actor.global_position
	var stick:Vector2=controls.stick_rest()
	touch_on(stick,42,true)
	for i in 180:
		var diff:=planar(target-actor.global_position)
		if diff.length()<=.11:break
		var want:=Basis(Vector3.UP,-actor.yaw)*diff.normalized()
		var e:=InputEventScreenDrag.new();e.index=42;e.position=root.get_final_transform()*(stick+Vector2(want.x,want.z)*(controls.STICK_RADIUS*controls.control_scale()*.64))
		Input.parse_input_event(e);Input.flush_buffered_events()
		await physics_frame
	touch_on(stick,42,false);await phys(23)
	var feet:=actor.global_position
	if not check(planar(feet-target).length()<.30 and feet.distance_to(start)>2.0 and actor.is_on_floor(),"Guest walks under real touch to measured clear road point"):return
	if not check(proxy.visible and proxy.collision_layer==16 and inside_native_car(proxy,.035).is_empty(),"visible Host car proxy initially solid but outside Guest capsule"):return
	mark("guest-ready.json",{"at":str(feet)})
	if not check(await wait_for(func()->bool:return seen("drive-begin.json"),16.),"authoritative real driving started"):return
	var solid_overlap:=0;var deep_overlap:=0;var visible_overlap:=0;var observations:=0
	var first_solid:={};var worst_dist:=0.;var peak_delta:=0.;var exact_list:=[]
	var beginning:=proxy.global_position;var prev:=actor.global_position;var started_at:=Time.get_ticks_msec()
	while observations<900 and Time.get_ticks_msec()-started_at<22000:
		var move:=actor.global_position.distance_to(prev);prev=actor.global_position
		peak_delta=maxf(peak_delta,move);worst_dist=maxf(worst_dist,actor.global_position.distance_to(feet))
		observations+=1
		var deep:=not inside_native_car(proxy,.048).is_empty()
		var touches:=not inside_native_car(proxy,0.).is_empty()
		solid_overlap+=int(touches)
		deep_overlap+=int(deep)
		visible_overlap+=int(deep and proxy.visible and proxy.collision_layer!=0)
		if deep and exact_list.size()<8:
			exact_list.append({"i":observations,"car":str(proxy.global_position),"actor":str(actor.global_position),"layer":proxy.collision_layer,"actor_enabled":actor.enabled,"floor":actor.is_on_floor()})
		if seen("drive-done.json") and observations>55:break
		await physics_frame
	var proof={"observations":observations,"solid_overlap_frames":solid_overlap,"deep_overlap_frames":deep_overlap,"deep_visible_solid_frames":visible_overlap,"sampled":exact_list,"local_body_peak_step":peak_delta,"local_body_push_m":worst_dist,"last_guest":str(actor.global_position),"proxy_m":proxy.global_position.distance_to(beginning),"received_car_packets":game.lan.received_car_snapshots,"received_players":game.lan.received_snapshots}
	print("C9_GUEST_CAPSULE_CONTINUITY ",JSON.stringify(proof))
	if "--assert-old-overlap" not in OS.get_cmdline_user_args():
		var done:Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("drive-done.json")))
		if not done is Dictionary:
			check(false,"observed actual owner completion receipt");mark("guest-trace.json",proof);return
		var owner_end:=p3(done.final_at)
		var held:=proxy.global_position
		var stopped_gap:=held.distance_to(owner_end)
		check(proof.received_car_packets>=4 and done.travel_m>8.8 and proof.proxy_m>2. and stopped_gap>2.0,"real owner continued behind a temporarily held visible solid local proxy")
		check(solid_overlap==0 and deep_overlap==0 and proxy.visible and proxy.collision_layer==16 and worst_dist<.25,"no native contact overlap or lurch at any counted committed frame; replica does not become a ghost")
		var leave:=actor.global_position+side*2.65
		var release_overlap:=0
		touch_on(stick,42,true)
		for i in 165:
			release_overlap+=int(not inside_native_car(proxy,.048).is_empty())
			var diff:=planar(leave-actor.global_position)
			if diff.length()<=.12:break
			var want:=Basis(Vector3.UP,-actor.yaw)*diff.normalized()
			var e:=InputEventScreenDrag.new();e.index=42;e.position=root.get_final_transform()*(stick+Vector2(want.x,want.z)*(controls.STICK_RADIUS*controls.control_scale()*.64))
			Input.parse_input_event(e);Input.flush_buffered_events()
			await physics_frame
		touch_on(stick,42,false)
		var conformed:=await wait_for(func()->bool:return proxy.global_position.distance_to(owner_end)<.28 and proxy.visible and proxy.collision_layer==16,8.)
		var progressed:=planar(actor.global_position-feet).length()
		print("C9_GUEST_NATURAL_RELEASE ",JSON.stringify({"physically_solid":proxy.collision_layer==16,"visible":proxy.visible,"release_overlap_frames":release_overlap,"guest_m":progressed,"held_gap_m":stopped_gap,"owner_distance_m":proxy.global_position.distance_to(owner_end),"grounded":actor.is_on_floor()}))
		check(conformed and progressed>2.1 and actor.is_on_floor() and release_overlap==0,"original owner target converges actively and physically after ordinary touch sidestep")
		mark("guest-trace.json",proof)
	else:
		mark("guest-trace.json",proof)
		check(proof.proxy_m>7.5 and proof.received_car_packets>=4,"Guest observed exact Host through live native snapshots")
		check(deep_overlap>0,"baseline reproducibly enters local capsule with an already-solid remote proxy")
func qa_local_port()->int:return 28478
func run()->void:
	var a:=OS.get_cmdline_user_args()
	if a.size()<2 or a[0] not in ["host","guest"]:quit(2);return
	role=a[0];directory=a[1]
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(8);game=current_scene
	if game==null or not is_instance_valid(game.lan):quit(2);return
	game.lan.session_port=qa_local_port()
	if role=="host":game.lan.bind_address="127.0.0.1"
	if not check(await tap("FriendButton"),"actual Friends title controls"):quit(1);return
	if role=="host":
		if not check(await tap("HostButton"),"actual Host title controls"):quit(1);return
		mark("host-bound",true)
		if not check(await wait_for(func()->bool:
			var b:=button("LobbyStartButton")
			return is_instance_valid(b) and not b.disabled and b.text=="Якҷоя оғоз кардан",60.),"real authenticated private peer waiting for Start"):quit(1);return
		if not check(await tap("LobbyStartButton"),"actual native Host starts room"):quit(1);return
	else:
		if not check(await wait_for(func()->bool:return seen("host-bound"),55.),"host local lobby ready"):quit(1);return
		var input:=game.menu.find_child("HostAddress",true,false) as LineEdit
		input.text="127.0.0.1"
		if not check(await tap("JoinButton"),"actual Guest joins private localhost"):quit(1);return
	if not check(await wait_for(func()->bool:
		return is_instance_valid(game.session) and game.session.active() and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready and game.lan.phase=="playing" and is_instance_valid(game.lan.remote_actor) and game.lan.received_snapshots>1 and game.lan.received_car_snapshots>2,90.),"real local peers exchange player and car snapshots"):quit(1);return
	s=game.session;actor=s.visitor;map=s.world;controls=s.visit_controls
	if role=="host":await pilot()
	else:await observe_guest()
	print("C9_NATIVE ",role," ",checks-failures,"/",checks)
	quit(1 if failures else 0)
