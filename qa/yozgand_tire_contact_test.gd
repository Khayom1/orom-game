extends SceneTree
## Native Godot solver; same trim/speed/brake and identical untagged geometry.
## No basing pass/fail on telemetry labels alone: measure world-space stopping
## distance, coasting loss and split-surface yaw. -- stock adds actual map/menu.
const Chassis=preload("res://game/yozgand/fleet/runtime/chassis/road_chassis_3d.gd")
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
var checks:=0
var failed:=0
var hits:=[0,0,0,0,0]
func test(value:bool,label:String)->void:
	checks+=1
	if not value:
		failed+=1
		printerr("TIRE_FAIL ",label)
func ticks(n:int)->void:
	for _i in n:await physics_frame
func _initialize()->void:run.call_deferred()
func sample(at:Vector3,lane:int)->String:
	hits[lane]+=1
	if lane==1 or lane==4:return "grass"
	if lane==2 and at.x>20.:return "grass"
	return "dry_asphalt"
func run()->void:
	if "stock" in OS.get_cmdline_user_args():
		await stock()
	else:
		await rig()
	print("TIRE_CONTACT_NATIVE ",checks-failed,"/",checks)
	quit(1 if failed else 0)
func rig()->void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(150.,1.,300.)
	col.shape=box
	col.position.y=-.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	var cars:Array[RigidBody3D]=[]
	for lane in 5:
		var car=Chassis.new()
		test(car.configure("opel_astra_g"),"configured native car")
		car.position=Vector3(lane*10.,car.get_spawn_origin_height_m(),0.)
		car.ground_surface_at=sample.bind(lane)
		floor_body.get_parent().add_child(car)
		cars.append(car)
	await ticks(45)
	for i in 5:
		test(hits[i]==4,"one first lookup per stationary tire")
		var car=cars[i]
		var wheels:Array=car.get_telemetry().wheels
		test(wheels.size()==4 and wheels.all(func(w)->bool:return w.grounded),"four real wheel-ground rays, lane %d"%i)
		if i==2:
			test(wheels[0].surface_id=="dry_asphalt" and wheels[1].surface_id=="grass" and wheels[2].surface_id=="dry_asphalt" and wheels[3].surface_id=="grass","one body supports split material")
			test(wheels[0].mu>wheels[1].mu+.25,"split-wheel friction coefficients reach solver")
		var start_speed:=12.
		car.linear_velocity=Vector3(0,0,-start_speed)
		car._omega.fill(start_speed/float(car.get_vehicle_spec().radius)) # matched spinning wheels, once
		car.set_driver_inputs(0.,1. if i<3 else 0.,0.)
	var max_yaw:=0.
	var max_force_difference:=0.
	var prev:Array=hits.duplicate()
	for frame in 200:
		await physics_frame
		var split=cars[2]
		max_yaw=maxf(max_yaw,absf(split.global_rotation.y))
		var w:Array=split.get_telemetry().wheels
		max_force_difference=maxf(max_force_difference,absf(float(w[0].longitudinal_force_n))-absf(float(w[1].longitudinal_force_n)))
		for i in 5:
			if hits[i]-int(prev[i])>1:test(false,"steady movement looked up >1 tire per tick")
		prev=hits.duplicate()
	var dry_stop:float=-cars[0].position.z
	var grass_stop:float=-cars[1].position.z
	var dry_coast:float=-cars[3].linear_velocity.z
	var grass_coast:float=-cars[4].linear_velocity.z
	test(dry_stop>3. and grass_stop>dry_stop*1.2,"grass lengthens measured stop by at least 20 percent")
	test(cars[0].linear_velocity.length()<.2 and cars[1].linear_velocity.length()<.2,"both surfaces actually stop")
	test(dry_coast>grass_coast+.45,"unbraked grass rolling resistance dissipates more speed")
	test(max_yaw>.055 and max_force_difference>300.,"split-wheel native braking forces yaw vehicle")
	var before:int=hits[0]
	await ticks(40)
	test(hits[0]==before,"no more map lookups once parked")
	var row:Dictionary=cars[0].get_vehicle_spec()
	var dry:=Catalog.surface_properties("packed_dirt",0.,row)
	var damp:=Catalog.surface_properties("damp_packed_dirt",0.,row)
	var mud:=Catalog.surface_properties("mud",0.,row)
	test(dry.x>damp.x and damp.x>mud.x and damp.y>dry.y and damp.y<mud.y,"damp earth is not dry tarmac or deep mud")
	# Collider material must override a geographic road below that collider.
	floor_body.set_meta("road_surface","gravel")
	await ticks(2)
	test(cars[0].get_telemetry().wheels.all(func(w)->bool:return w.surface_id=="gravel"),"authored collider tag priority")
	print("TIRE_RIG stop paved/grass m=",dry_stop,"/",grass_stop," coast mps=",dry_coast,"/",grass_coast," split yaw rad=",max_yaw," split brake N=",max_force_difference," calls=",hits)
	for car in cars:car.queue_free()
	floor_body.queue_free()
	await process_frame
func stock()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var button:=current_scene.find_child("SoloButton",true,false) as Button
	test(button!=null,"stock title solo button")
	if button==null:return
	button.pressed.emit()
	var session:CanvasLayer
	for i in 1200:
		await physics_frame
		session=current_scene.get("session")
		if is_instance_valid(session) and is_instance_valid(session.fleet) and session.fleet.parking_ready and session.visit_controls.enabled:break
	test(is_instance_valid(session) and is_instance_valid(session.fleet) and session.fleet.parking_ready,"stock map mounted")
	if not is_instance_valid(session) or not is_instance_valid(session.fleet) or not session.fleet.parking_ready:return
	var fleet:Node=session.fleet
	var car:RigidBody3D=fleet.cars[0]
	test(fleet.cars.size()==4 and fleet.cars.all(func(c)->bool:return c.freeze and c.get_telemetry().is_empty()),"parked fleet performs zero tire sampling")
	test(car.ground_surface_at.is_valid(),"stock body resolver connected")
	var contact=preload("res://game/yozgand/world_contact.gd").for_world(session.world)
	var sound:Node=session.district_sound
	test(car.ground_surface_at.get_object()==contact,"four-wheel solver uses the physical map directly")
	test(is_instance_valid(sound) and sound.get("_world_contact")==contact,"sound and traction share one authored contact map")
	if not is_instance_valid(sound):return
	sound.set_enabled(false)
	var point_probe:=Vector3(-122.,0.,111.575)
	test(sound.outdoor_material_at(point_probe)==&"gravel" and car.ground_surface_at.call(point_probe)==&"gravel",
		"muting ambience keeps ground and traction profile identical")
	sound.set_enabled(true)
	test(contact.tire_surface_at(Vector3.INF)==&"dry_asphalt" and contact.damp_ground_weight(Vector3.INF)==0.0,
		"invalid coordinates cannot query roads or trigger a wet response")
	var point:Vector3=fleet.door_position(car,0)
	point.y=session.world.visit_floor_at(point.x,point.z)+.055
	session.visitor.global_position=point
	session.visitor.last_safe_position=point
	await ticks(6)
	session.visit_controls._activate(&"context")
	await ticks(9)
	test(fleet.is_driver() and fleet.current==car,"boarded real driver seat")
	var wheels:Array=car.get_telemetry().get("wheels",[])
	test(wheels.size()==4 and wheels.all(func(w)->bool:return w.grounded and w.surface_id=="packed_dirt"),"stock bay grips earth on all wheels, not fake asphalt")
	var map_cases:=[[session.world.corridor.point_at(4200.),"dry_asphalt"],[session.world.panj.to_global(Vector3(0.,0.,-10.)),"dry_asphalt"],[Vector3(-203.295,0.,389.95),"dry_asphalt"],[Vector3(-122.,0.,111.575),"gravel"],[Vector3(380.,0.,200.),"grass"]]
	for pair in map_cases:
		var mat:String=car.ground_surface_at.call(pair[0])
		test(mat==pair[1],"mapped sample %s expected %s, got %s"%[pair[0],pair[1],mat])
	session.visit_controls.keyboard_keys[KEY_W]=true
	var from:Vector3=car.position
	await ticks(100)
	session.visit_controls.keyboard_keys.erase(KEY_W)
	session.visit_controls.keyboard_keys[KEY_SPACE]=true
	await ticks(125)
	session.visit_controls.keyboard_keys.erase(KEY_SPACE)
	test(from.distance_to(car.position)>.3 and car.linear_velocity.length()<.35 and car.observed().engine_running,"real throttle, travel and service brake keep crank alive on mapped earth")
	session.visit_controls._activate(&"exit_vehicle")
	await ticks(8)
	test(not fleet.aboard and car.freeze,"park and return to walker")
	print("TIRE_STOCK bay wheels=",wheels.map(func(w)->String:return w.surface_id)," displacement=",car.position.distance_to(from))
	# An actual primary road, not an additive test floor. Spawn a test chassis
	# at its outer line with its wheelbase parallel to the road; both wheels
	# hit the same terrain type of collider but not the same mapped material.
	var a:=Vector2(-194.05,438.36);var b:=Vector2(-212.54,341.54)
	var along:=(b-a).normalized()
	var side:=Vector2(-along.y,along.x)
	var centre:=(a+b)*.5+side*3.60
	var world:Node3D=session.world
	var ground:=Vector3(centre.x,world.visit_floor_at(centre.x,centre.y),centre.y)
	session.visitor.global_position=ground+Vector3(5.,.20,0.)
	session.visitor.last_safe_position=session.visitor.global_position
	world.set_visit_focus(ground)
	await ticks(25)
	var probe=Chassis.new()
	test(probe.configure("opel_astra_g"),"configured stock-road split probe")
	probe.ground_surface_at=car.ground_surface_at
	probe.basis=Basis.looking_at(Vector3(along.x,0,along.y),Vector3.UP)
	probe.position=ground+Vector3.UP*(probe.get_spawn_origin_height_m()+.12)
	world.add_child(probe)
	probe.set_driver_inputs(0.,1.,1.)
	await ticks(40)
	var ids:Array=probe.get_telemetry().wheels.map(func(w)->String:return w.surface_id)
	test(ids[0]==ids[2] and ids[1]==ids[3] and ids[0]!=ids[1] and "dry_asphalt" in ids and "" not in ids,"real split street edge reaches four wheel rays "+str(ids))
	print("TIRE_STOCK_SPLIT ",ids)
	probe.queue_free()
	if "damp" in OS.get_cmdline_user_args():
		await check_film(session,car)
	current_scene.queue_free()
	await process_frame


func check_film(session:CanvasLayer,car:RigidBody3D)->void:
	# Combined water + tire regression. Put one side of a stock chassis on the
	# narrow *authored* moist strip; the other side stays on dry ground.
	var world:Node3D=session.world
	var film:Dictionary={}
	for reach:Dictionary in world.get_node("DocumentedWaterPoints").placements:
		if reach.wetness>.5:film=reach
	test(not film.is_empty(),"authored Chorsu reach exists")
	if film.is_empty():return
	var a:=Vector2(film.coordinates[1][0],film.coordinates[1][1])
	var b:=Vector2(film.coordinates[2][0],film.coordinates[2][1])
	var along:=(b-a).normalized()
	var right:=Vector2(-along.y,along.x)
	var contact:=a.lerp(b,.48)
	var probe=Chassis.new()
	probe.configure("opel_astra_g")
	probe.ground_surface_at=car.ground_surface_at
	var centre:=contact+right*float(probe.get_vehicle_spec().track.x)*.5
	var origin:=Vector3(centre.x,world.visit_floor_at(centre.x,centre.y),centre.y)
	var walker_xz:=centre+right*4.
	session.visitor.global_position=Vector3(walker_xz.x,world.visit_floor_at(walker_xz.x,walker_xz.y)+.15,walker_xz.y)
	session.visitor.last_safe_position=session.visitor.global_position
	world.set_visit_focus(origin)
	await ticks(45)
	probe.position=origin+Vector3.UP*(probe.get_spawn_origin_height_m()+.09)
	probe.basis=Basis.looking_at(Vector3(along.x,0,along.y),Vector3.UP)
	world.add_child(probe)
	probe.set_driver_inputs(0.,1.,1.)
	await ticks(45)
	var wheels:Array=probe.get_telemetry().wheels
	var ids:Array=wheels.map(func(w)->String:return w.surface_id)
	test(wheels.size()==4 and wheels.all(func(w)->bool:return w.grounded),"four real tire rays stay supported on sloped ditch bank")
	test("packed_dirt" in ids and "damp_packed_dirt" in ids,"native split damp and dry soil "+str(ids))
	print("TIRE_STOCK_CHORSU ",ids)
	probe.queue_free()
