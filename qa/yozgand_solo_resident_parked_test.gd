extends SceneTree
## Real stock title, real settlement and fleet hull. Staging moves the observer
## and a parked car only; neither the NPC nor its itinerary is driven by QA.
var passed:=0
var failed:=0
var game:Node3D
var session:CanvasLayer
var host:Node3D
var person:CharacterBody3D

func _initialize()->void:
	run.call_deferred()

func check(value:bool,label:String)->bool:
	if value:passed+=1
	else:failed+=1;printerr("RESIDENT_FAIL ",label)
	return value

func frames(n:int)->void:
	for _i in n:await physics_frame

func tap(name:String)->bool:
	var b:=game.find_child(name,true,false) as Button
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var point:=root.get_final_transform()*b.get_global_rect().get_center()
	for pressed in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0;event.position=point;event.pressed=pressed
		Input.parse_input_event(event);Input.flush_buffered_events()
		await process_frame
	return true

func position_at(q:Vector2)->Vector3:
	return Vector3(q.x,session.world.visit_floor_at(q.x,q.y),q.y)

func look_from(q:Vector2)->void:
	session.visitor.reset_motion()
	session.visitor.global_position=position_at(q)+Vector3.UP*.15
	session.visitor.last_safe_position=session.visitor.global_position
	session.world.set_visit_focus(session.visitor.global_position)

func block_route(car:RigidBody3D,index:int)->void:
	var sample:Vector2=host.route_points[index]
	var direction:Vector2=(sample-host.route_points[index-1]).normalized()
	var pose:=Basis.looking_at(Vector3(direction.x,0.,direction.y),Vector3.UP)
	car.freeze=true
	car.global_transform=Transform3D(pose,position_at(sample)+Vector3.UP*car.get_spawn_origin_height_m())

func run()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	game=current_scene as Node3D
	if not check(await tap("SoloButton"),"real Solo title tap"):await finish();return
	for _i in 1400:
		await process_frame
		session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active() and session.fleet.parking_ready:break
	if not check(is_instance_valid(session) and session.active() and session.fleet.parking_ready,"stock world plus native fleet ready"):await finish();return
	host=session.world.get_node_or_null("SoloVergeWalk")
	if not check(is_instance_valid(host) and host.household_address==122 and host.route_points.size()>=10 and host.route_points[0].distance_to(host.route_points[-1])>58.,"documented household gate and street"):await finish();return
	check(not is_instance_valid(host.resident),"no NPC body or mesh loaded while far from route")
	var market:Node=host._land.get_node("DistrictMarketLife");market.clock.elapsed=0.
	var mid_index:=int(host.route_points.size()/2);var midpoint:Vector2=host.route_points[mid_index]
	look_from(midpoint+Vector2(0.,6.))
	for _i in 125:
		await physics_frame
		person=host.resident
		if is_instance_valid(person) and person.is_on_floor():break
	if not is_instance_valid(person):
		print("VISIT_NOT_SPAWNED minute=",host.minute()," day=",host.day_to_visit()," near=",session.visitor.global_position)
		for point:Vector2 in host.route_points:
			var v:=position_at(point)
			var query:=PhysicsRayQueryParameters3D.create(v+Vector3.UP*.5,v-Vector3.UP*.5,1)
			var hit:=host.get_world_3d().direct_space_state.intersect_ray(query)
			print("VISIT_SAMPLE ",point," valid=",host._land.valid_visit_position(v)," y=",v.y," floor=",hit.get("position")," normal=",hit.get("normal"))
	if not check(is_instance_valid(person) and person.is_on_floor(),"visible resident physically standing by house 122"):await finish();return
	var model:Dictionary=person.avatar.diagnostics()
	check(model.authored_skin and model.model==4 and int(model.bones)>=70,"authored textured skin, not proxy capsule")
	check(person.get_meta("district_household")== "family_02" and person.get_meta("district_address")==122,"no new household")
	var baseline:=0
	while person.completed_legs<1 and baseline<5500:
		baseline+=1;await physics_frame
	check(person.completed_legs==1 and baseline<5100,"unblocked native walk completes first route leg: %s ticks"%baseline)
	var car:RigidBody3D=session.fleet.cars[0]
	var original:=car.global_transform
	block_route(car,mid_index)
	# A normally parked hull straddles the edge, rather than sealing the whole verge.
	var toward_road:Vector2=-host.outward*.72
	car.global_position+=Vector3(toward_road.x,0.,toward_road.y)
	check(person.get_meta(&"district_intent")==&"visiting_neighbour" and person.get_meta(&"neighbour_address")==136,"actual named neighbour instead of a 16 m turnaround")
	await frames(85)
	check(person.completed_legs==1 and person.route.is_empty(),"stay for visit instead of immediate reversal")
	# Advance only the shared clock past visiting time to exercise the trip back.
	market.clock.elapsed+=25.
	var previous:=person.global_position
	var step:=0.
	var collision_count:=0
	var empty_floor_count:=0
	var checks:=0
	var waited:=false
	var path_held:=true
	var deviation:=0.
	var observed_goal:=false
	var expected:=position_at(host.route_points[0])
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.26;capsule.height=1.62
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=capsule;q.collision_mask=16
	var a:Vector2=host.route_points[1];var b:Vector2=host.route_points[-1]
	for _i in 6000:
		await physics_frame
		if person.completed_legs>=2:break
		var now:=person.global_position
		step=maxf(step,now.distance_to(previous));previous=now
		q.transform=Transform3D(Basis.IDENTITY,now+Vector3.UP*.85)
		if not person.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():collision_count+=1
		if not person.is_on_floor():empty_floor_count+=1
		var here:=Vector2(now.x,now.z)
		if here.distance_to(midpoint)<3.5:deviation=maxf(deviation,here.distance_to(Geometry2D.get_closest_point_to_segment(here,a,b)))
		if person.obstacle_steering.waiting:
			waited=true;checks+=1
			path_held=path_held and person.destination.distance_to(expected)<.15
		observed_goal=observed_goal or person.destination.distance_to(expected)<.15
	var metrics:Dictionary=person.obstacle_steering.diagnostics()
	print("VISIT_STATE feet=",person.global_position," target=",person.destination," next=",person.route," trip=",person.get_meta(&"district_intent")," goal_off=",host.outside_lane(person.destination)," actor_off=",host.outside_lane(person.global_position)," barrier=",car.global_position)

	check(waited and checks>3 and path_held and observed_goal,"yields while preserving original household goal")
	check(person.completed_legs==2 and metrics.detours>=1 and deviation>.42,"walks around actual frozen car and still reaches home gate")
	check(collision_count==0 and step<.13 and empty_floor_count<=4,"no hull interpenetration, airborne shortcut, or teleport: %s/%s/%s"%[collision_count,step,empty_floor_count])
	check(car.freeze and car.global_position.distance_to(position_at(midpoint)+Vector3.UP*car.get_spawn_origin_height_m()+Vector3(toward_road.x,0.,toward_road.y))<.02,"parked car stays parked through detour")
	# A finished home visit is not a command for another endless lap.
	car.global_transform=original
	await frames(220)
	check(person.finished and person.completed_legs==2 and person.route.is_empty(),"stays home after return, no endless patrol")
	var dest:=person.global_position
	await frames(70)
	check(person.global_position.distance_to(dest)<.035,"does not move again until a new day's scheduled departure")
	check(int(metrics.peak_global_queries_per_physics_tick)<=int(metrics.query_limit),"bounded native planner query budget")
	look_from(Vector2(-150.,-8.))
	await frames(25)
	check(not person.is_physics_processing() and is_instance_valid(person),"offscreen actor stops simulation and retains location")
	print("RESIDENT_NATIVE unblocked_ticks=",baseline," blocked_wait_ticks=",checks," side_m=",deviation," max_step_m=",step," overlaps=",collision_count," planner=",metrics)
	await finish()

func finish()->void:
	print("SOLO_RESIDENT_NATIVE ",passed,"/",passed+failed)
	if is_instance_valid(game):game.queue_free()
	await process_frame
	quit(1 if failed else 0)
