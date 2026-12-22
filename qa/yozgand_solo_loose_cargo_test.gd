extends SceneTree
## Start at actual menu, observe native physics/rigid contacts in the stock map.
## For repeatable bumper contact ONLY, place one existing prop in the test car's bay.
var passed:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func ck(value:bool,label:String)->void:
	if value:passed+=1
	else:failed+=1;printerr("CARGO_FAIL ",label)
func steps(n:int)->void:
	for i in n:await physics_frame
func tap(c:Control,action:StringName)->void:
	var centers:Dictionary=c.action_centers()
	if not centers.has(action):ck(false,"visible touch "+str(action));return
	var at:Vector2=centers[action]*Vector2(root.size)/c.viewport_size()
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=4;e.position=at;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await steps(1)
func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await steps(5)
	var game:=current_scene
	game.find_child("SoloButton",true,false).pressed.emit()
	for i in 2100:
		await physics_frame
		if game.mount_stage=="ready" and is_instance_valid(game.session) and game.session.fleet.parking_ready:break
	var s:CanvasLayer=game.session
	if not is_instance_valid(s) or not s.fleet.parking_ready:ck(false,"menu -> Solo");quit(1);return
	await steps(160)
	var cargo:=s.world.get_node_or_null("DistrictLooseCargo") as Node3D
	var parts:=get_nodes_in_group(&"orom_solo_reactive")
	ck(cargo!=null and parts.size()==4,"four authored objects without blocking spawn: "+str(parts.map(func(n:Node):return n.name)))
	if parts.size()!=4:quit(1);return
	ck(not cargo.is_physics_processing(),"no ongoing controller physics scans")
	var crate:RigidBody3D=cargo.get_node("GateProduceCrate")
	var can:RigidBody3D=cargo.get_node("GateReturnCan")
	for b:RigidBody3D in parts:
		ck(b.sleeping and b.can_sleep and not b.is_processing() and not b.is_physics_processing(),"parked idle "+str(b.name))
		ck(b.get_child_count()==2 and b.get_child(0) is CollisionShape3D,"one solver shape and one visual "+str(b.name))
	ck(crate.get_meta("impact_material")==&"wood" and can.get_meta("impact_material")==&"metal" and crate.mass!=can.mass,"wood and metal differ")
	ck(crate.get_child(1).mesh==cargo.get_node("YardProduceCrate").get_child(1).mesh and can.get_child(1).mesh==cargo.get_node("YardReturnCan").get_child(1).mesh,"shared geometry")
	ck(not crate.call("apply_solo_impact",&"forged",Vector3.RIGHT,1.) and not crate.call("apply_solo_impact",&"arcade",Vector3.INF,.7) and crate.sleeping,"no malformed impact")
	# Mass-only controls: reuse the real native scene rigid-body implementation,
	# with solver contact disabled for a short, repeatable equal-input comparison.
	var calibration:Array[RigidBody3D]=[]
	for body_mass:float in [3.8,6.2]:
		var body:RigidBody3D=preload("res://game/yozgand/props/solo_loose_cargo.gd").Package.new()
		body.mass=body_mass
		body.gravity_scale=0.
		body.collision_layer=0;body.collision_mask=0
		s.world.add_child(body)
		body.global_position=s.visitor.global_position+Vector3.UP*(6.+body_mass)
		calibration.append(body)
	await steps(3)
	for body:RigidBody3D in calibration:
		ck(bool(body.call("apply_solo_impact",&"punch",Vector3.RIGHT,.35)),"equal input applies to each test mass")
	await steps(3)
	var light_speed:float=calibration[0].linear_velocity.x
	var heavy_speed:float=calibration[1].linear_velocity.x
	ck(light_speed>heavy_speed*1.5 and absf(light_speed*3.8-heavy_speed*6.2)<.14,"same contact, heavier object gains less speed")
	print("CARGO_MASS light=",light_speed," heavy=",heavy_speed)
	for body:RigidBody3D in calibration:body.queue_free()
	await steps(2)
	var actor:CharacterBody3D=s.visitor
	var c:Control=s.visit_controls
	var start:Vector3=can.global_position+Vector3.FORWARD*2.
	start.y=s.world.visit_floor_at(start.x,start.z)+.07
	actor.global_position=start;actor.last_safe_position=start;actor.velocity=Vector3.ZERO
	if not actor.first_person:await tap(c,&"camera")
	await steps(30)
	var dir:Vector3=can.global_position-actor.pivot.global_position
	actor.yaw=atan2(-dir.x,-dir.z);actor.pitch=atan2(dir.y,Vector2(dir.x,dir.z).length())
	await steps(40)
	await tap(c,&"prop_icon");await steps(38)
	var initial:=can.global_position
	var eye:Vector3=actor.camera.global_position
	var ray:=PhysicsRayQueryParameters3D.create(eye,eye-actor.camera.global_basis.z*18.,0xffffffff,[actor.get_rid()])
	print("CARGO_PICK ",actor.global_position," ",eye," ",can.global_position," ",s.world.get_world_3d().direct_space_state.intersect_ray(ray))
	ck(s.sidearm.phase==2,"ordinary icon opens local tool")
	await tap(c,&"prop_use");await steps(22)
	print("CARGO_TOUCH_DISPLACEMENT ",can.global_position.distance_to(initial)," charges=",s.sidearm.charges," active=",s.sidearm._available()," canloc=",can.global_position)
	ck(can.global_position.distance_to(initial)>.04 and s.sidearm.charges==5,"screen action moves actual metal object")
	ck(crate.sleeping,"adjacent uncontacted crate remains asleep")
	var car:RigidBody3D=s.fleet.cars[0]
	var door:Vector3=s.fleet.door_position(car,0)
	door.y=s.world.visit_floor_at(door.x,door.z)+.06
	actor.global_position=door;actor.last_safe_position=door;actor.velocity=Vector3.ZERO
	await steps(10)
	s.visit_controls._activate(&"context")
	await steps(7)
	ck(s.fleet.aboard and s.fleet.is_driver(),"board actual parked car")
	if not s.fleet.is_driver():quit(1);return
	# Brief, deliberately overlapping standstill fixture. Native contact exists,
	# but resting solver correction is not a driving impact.
	var spare:StaticBody3D=get_nodes_in_group(&"orom_curated_breakable")[2]
	var saved:=spare.global_transform
	spare.global_position=car.to_global(car.get_visual_datum_local_m()+Vector3(.42,.18,-1.80))
	await steps(5)
	ck(is_instance_valid(spare) and spare in car.get_colliding_bodies(),"stationary real contact does not fracture an article")
	if is_instance_valid(spare):spare.global_transform=saved
	await steps(5)
	var place:Vector3=car.to_global(car.get_visual_datum_local_m()+Vector3(0,0,-3.20))
	place.y=s.world.visit_floor_at(place.x,place.z)+.215
	crate.global_position=place;crate.linear_velocity=Vector3.ZERO;crate.angular_velocity=Vector3.ZERO;crate.sleeping=false
	# Place one original ceramic farther ahead; both branches are contact-driven.
	var pots:=get_nodes_in_group(&"orom_curated_breakable")
	var pot:StaticBody3D=pots[0]
	var target:Vector3=car.to_global(car.get_visual_datum_local_m()+Vector3(.43,0,-5.2))
	target.y=s.world.visit_floor_at(target.x,target.z)
	pot.global_position=target
	await steps(12)
	var from:=crate.global_position
	s.visit_controls.keyboard_keys[KEY_W]=true
	var did_contact:=false
	for f in 235:
		await physics_frame
		if crate in car.get_colliding_bodies():did_contact=true
		if did_contact and not is_instance_valid(pot):break
	s.visit_controls.keyboard_keys.erase(KEY_W)
	s.visit_controls.keyboard_keys[KEY_SPACE]=true
	await steps(60)
	print("CARGO_DRIVE native_contact=",did_contact," crate_m=",crate.global_position.distance_to(from)," ceramics=",get_nodes_in_group(&"orom_curated_breakable").size()," car_end=",car.global_position)
	ck(did_contact and crate.global_position.distance_to(from)>.25,"real driven bumper moves wooden cargo")
	ck(not is_instance_valid(pot) and get_nodes_in_group(&"orom_curated_breakable").size()==2,"real car contact removes exactly its ceramic")
	ck(get_nodes_in_group(&"orom_solo_reactive").size()==4,"no new prop allocation from collisions")
	await steps(180)
	ck(can.sleeping,"metal at rest returns to native sleep")
	print("SOLO_CARGO ",passed,"/",passed+failed)
	game.queue_free();await steps(4)
	quit(1 if failed else 0)
