extends SceneTree
var count:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func ok(passed:bool,what:String)->void:
	count+=1
	if not passed:
		failed+=1
		printerr("DISTRICT_FLEET_FAIL ",what)
func ticks(n:int)->void:
	for _i in n:await physics_frame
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
	await ticks(42)
	if current_scene==null:quit(2);return
	var s:CanvasLayer=current_scene.get("session")
	var f:Node3D=s.fleet
	if f==null:quit(2);return
	ok(f.parking_ready and f.cars.size()==3 and f.failures.is_empty(),"three gray Astra bodies: "+str(f.failures))
	var tallies:Dictionary={}
	var ids:Dictionary={}
	var actor: Node3D=s.visitor
	var spawn:Vector3=s.world.arrival_marker()
	var closest:=INF
	var farthest:=0.
	for car:RigidBody3D in f.cars:
		var range_m:=car.global_position.distance_to(spawn)
		closest=minf(closest,range_m);farthest=maxf(farthest,range_m)
		ids[car.instance_id]=true
		tallies[car.model_key]=int(tallies.get(car.model_key,0))+1
		ok(car.freeze and not car.is_processing() and car.get_node_or_null("FleetVisual")!=null,"parked, art visible, asleep "+car.instance_id)
		for hull:CollisionShape3D in car.find_children("*","CollisionShape3D",true,false):
			var q:=PhysicsShapeQueryParameters3D.new()
			q.shape=hull.shape;q.transform=hull.global_transform
			q.collision_mask=1|4|8|16;q.exclude=[car.get_rid()]
			ok(s.world.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty(),"hull is clear of scene and other cars "+car.instance_id)
	ok(ids.size()==2 and tallies.get("opel_astra_g",0)==2 and f.cars.all(func(c:RigidBody3D):return c.get_meta("paint_id","")=="gray"),"two distinct Astra bodies with shared gray paint")
	var cars:Array=f.cars
	if cars.size()!=3:quit(1);return
	var car:RigidBody3D=cars[0]
	var target:Vector3=f.door_position(car,0)
	actor.global_position=target+Vector3.UP*.06
	actor.last_safe_position=actor.global_position
	await ticks(4)
	ok(f.selected==car and s.visit_controls.context_action==&"district_vehicle_enter","Astra driver-side local prompt")
	s.visit_controls.action_requested.emit(&"district_vehicle_enter")
	await ticks(14)
	ok(f.aboard and f.current==car and not car.freeze and s.visit_controls.vehicle_mode,"Astra enters actual district chassis")
	s.visit_controls.keyboard_keys[KEY_W]=true
	var start:Vector3=car.global_position
	var peak:=0.
	for _i in 150:
		await physics_frame
		peak=maxf(peak,car.linear_velocity.length())
	s.visit_controls.keyboard_keys.erase(KEY_W)
	s.visit_controls.keyboard_keys[KEY_SPACE]=true
	await ticks(90)
	s.visit_controls.keyboard_keys.erase(KEY_SPACE)
	ok(start.distance_to(car.global_position)>.35 and peak>.45,"real movement / wheel torque: "+str(car.observed()))
	ok(not car.freeze and f.is_driver(),"one occupied driver owns motion")
	s.visit_controls.action_requested.emit(&"exit_vehicle")
	await ticks(8)
	ok(not f.aboard and car.freeze and not s.visit_controls.vehicle_mode,"safe exit and park")
	print("YOZGAND_DISTRICT_FLEET ",count-failed,"/",count," ",tallies," spawn ranges ",closest,"..",farthest)
	current_scene.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
