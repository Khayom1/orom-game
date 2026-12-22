extends SceneTree
## Two full bypasses and the east visitor approach. Stock streamed ground,
## town geometry, pickup, resident, boarding, steering and tyre physics.
## No background traffic, timetable, NPC job or real-device claim.
## Godot 4.6: --headless --fixed-fps 60 --script res://qa/chashmasor_street_test.gd
const Rural=preload("res://game/rural_layout.gd")
const Stream=preload("res://game/world_stream.gd")
const World=preload("res://game/rural_world.gd")
const Climate=preload("res://game/climate.gd")
const Pickup=preload("res://game/rural_pickup.gd")
const Resident=preload("res://game/village_resident.gd")
const Driver=preload("res://game/rural_driver.gd")
const Anchors=preload("res://game/rural_anchors.gd")
const CENTER:=Vector3(280,92,1530)
var tests:Array[bool]=[]
var stage:=Node3D.new()
var observer:=CharacterBody3D.new()
var stream:=Stream.new()
var world:=World.new()
var trips:Array[Dictionary]=[]

func _initialize()->void:_run.call_deferred()
func check(label:String,value:bool,data:Variant="")->void:
	tests.append(value)
	print(("PASS " if value else "FAIL ")+label+" "+str(data))

func ticks(n:int)->void:
	for i in n:await physics_frame

func _run()->void:
	root.add_child(stage)
	observer.position=CENTER
	stage.add_child(observer)
	stage.add_child(stream)
	stream.configure(StandardMaterial3D.new())
	stage.add_child(world)
	world.setup(observer,Climate.new(),stream)
	world.set_observers([CENTER,Vector3(280,92,1483),Vector3(324,92,1530),Vector3(280,92,1576)])
	var until:=Time.get_ticks_msec()+65000
	while Time.get_ticks_msec()<until:
		if is_instance_valid(world.town) and stream.is_area_ready(CENTER,56) and stream.is_area_ready(Vector3(324,92,1485.8),10):break
		await process_frame
	check("all new sites physically present on streamed terrain",is_instance_valid(world.town) and is_instance_valid(world.bazaar) and is_instance_valid(world.pharmacy) and is_instance_valid(world.shop) and stream.is_area_ready(CENTER,56))
	if not tests.back():await _finish();return
	await ticks(10)
	var data:=Anchors.describe(Rural.VILLAGES[1])
	var aligned:=true
	for i in 4:
		var start:Vector2=Rural.CHASHMASOR_WALKS[i][0]
		var end:Vector2=Rural.CHASHMASOR_WALKS[i][1]
		var prefix:String=Rural.VILLAGES[1].homes[i].id if i<3 else "chashmasor"
		var gate:Vector3=data.nodes[prefix+"_gate"]
		var lane:Vector3=data.nodes[prefix+"_lane"]
		aligned=aligned and absf(gate.z-start.y)<.001 and absf(lane.z-end.y)<.001 and absf(lane.x-end.x)<.001
	check("household and teahouse gates meet the new crossings",aligned)
	var walk:=Rural.road_path(Vector3(324,92,1530),CENTER)
	check("pasture now reaches the valley through the visitor junction",walk.has(Vector3(280,92,1485.8)) and walk.has(Vector3(324,92,1490.8)) and not walk.has(Vector3(190,75,1300)),walk)
	for i in Rural.CHASHMASOR_STREETS.size():
		var road:Dictionary=Rural.CHASHMASOR_STREETS[i]
		var path:Array[Vector3]=[]
		if i<2:path.append(Vector3(280,92,1488.5))
		path.append_array(road.points)
		if i<2:path.append(Vector3(280,92,1576))
		await _drive(road.id,path)
	await _finish()

func _drive(id:String,path:Array[Vector3])->void:
	var car:=Pickup.new()
	car.configure_owned({"id":"test_pickup","owner":"bog_aziz","home":"bog_home_03"},Rural.walk_height)
	car.position=path[0]+Vector3.UP*.75
	var forward:=path[1]-path[0]
	car.rotation.y=atan2(-forward.x,-forward.z)
	car.audio_enabled=false
	stage.add_child(car)
	car.set_observer(car.position)
	car.restore_cargo_manifest([{"slot":0,"item_id":"produce_a","label":"Зардолу","mass_kg":150.0},{"slot":1,"item_id":"produce_b","label":"Зардолу","mass_kg":150.0}])
	var actor:=Resident.new()
	actor.actor_id="bog_aziz"
	actor.home_id="bog_home_03"
	actor.visuals_enabled=false
	actor.position=car.transform*Vector3(-5.4,0,1.7)
	actor.position.y=Rural.walk_height(actor.position.x,actor.position.z)+.045
	stage.add_child(actor)
	var controller:=Driver.new()
	controller.configure(Rural.walk_height,Callable(),stream.is_area_ready,stream.pin_ground)
	controller.maximum_speed=4.0
	stage.add_child(controller)
	var done:Array=[]
	controller.trip_finished.connect(func(who,ok,reason):done.append({"who":who,"ok":ok,"reason":reason}))
	await ticks(100)
	var launched:=controller.begin_trip(actor,car,path)
	check(id+": start from supporting terrain",launched,{"car":car.position,"actor":actor.position})
	var distance:=0.0
	var samples:=0
	var four:=0
	var step:=0.0
	var last:=car.global_position
	for i in 6750:
		await physics_frame
		if controller.state=="idle":break
		car.set_observer(car.global_position)
		if controller.state=="drive":
			samples+=1
			if car.wheel_contacts.all(func(w):return w):four+=1
			distance=maxf(distance,Rural.road_distance(car.position.x,car.position.z))
			step=maxf(step,car.global_position.distance_to(last))
		last=car.global_position
	var summary:={"road":id,"state":controller.state,"done":done,"position":car.global_position,"samples":samples,"all_contacts":four,"peak_center_offset":distance,"peak_step":step,"driven":controller.driven_metres,"stops":controller.obstacle_stops,"reason":controller.block_reason}
	trips.append(summary)
	check(id+": actual pickup arrives and the driver exits",done.size()==1 and done[0].ok and car.global_position.distance_to(path.back())<2 and car.seat_of(actor)==-1,summary)
	check(id+": tyres stay on the surveyed road",samples>550 and float(four)/maxi(1,samples)>.98 and step<.20 and distance<1.65)
	controller.queue_free();car.queue_free();actor.queue_free()
	await ticks(15)

func _finish()->void:
	var ok:=tests.all(func(value):return value)
	print("CHASHMASOR_STREETS_",("OK" if ok else "FAILED")," ",tests.count(true),"/",tests.size()," ",JSON.stringify(trips))
	stream.shutdown()
	stage.queue_free()
	await ticks(12)
	quit(0 if ok else 1)
