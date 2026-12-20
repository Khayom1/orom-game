extends SceneTree
## The original near/far art, vehicle solver and material stack. The static
## block is a repeatable test obstacle. Input is a one-time approach velocity;
## all wall contact, rebound and cosmetics thereafter arise from native physics.
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const MARK_SHADER=preload("res://game/yozgand/fleet/runtime/stage/impact_finish.gdshader")
var total:=0
var failed:=0
var bay: Node3D
var wall:StaticBody3D
var camera:Camera3D
var art:=Visual.new()
var capture:=OS.get_environment("OROM_CAPTURE")
var observe_road:bool
var authored_world:Node
var road_at:=Vector3.ZERO
var road_basis:=Basis.IDENTITY
func fail_if(ok:bool,label:String)->void:
	total+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1
func ticks(n:int)->void:
	for i in n:await physics_frame
func _initialize()->void:run.call_deferred()
func build_obstacle(label:String,at:Vector3,dims:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.name=label
	var solid:=CollisionShape3D.new()
	var block:=BoxShape3D.new()
	block.size=dims
	solid.shape=block
	body.add_child(solid)
	bay.add_child(body)
	body.position=at
	return body
func take_png(car:RigidBody3D,label:String,heading:=0.)->void:
	if capture.is_empty() or DisplayServer.get_name()=="headless":return
	RenderingServer.render_loop_enabled=true
	var car_at:Vector3=car.get_meta("test_origin")
	# Same pose, camera and light after contact so no unrelated pixel deltas.
	camera.global_position=car_at+Vector3(-2.4,1.24,-4.9).rotated(Vector3.UP,heading)
	camera.look_at(car_at+Vector3(0,.23,-.16))
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	RenderingServer.render_loop_enabled=false
	var file:=capture.path_join(label+".png")
	fail_if(im.save_png(file)==OK,label+" native capture")
	print("CAPTURE ",file)
func finishes(car:RigidBody3D)->Array[ShaderMaterial]:
	var ms:Array[ShaderMaterial]=[]
	for node:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
		for i in node.mesh.get_surface_count():
			var src:=node.get_surface_override_material(i) as ShaderMaterial
			if src!=null and src.shader==MARK_SHADER:
				ms.append(src)
	return ms
func car_at(model:Dictionary,label:String,rise:float)->RigidBody3D:
	var car:RigidBody3D=Stage.new()
	var row:=model.duplicate()
	row.instance_id=label
	if not car.init_stage(row,art,Condition.new(true)):
		car.free();return null
	car.show_contact_paint=true
	bay.add_child(car)
	car.collision_mask=5
	car.road_query_mask=1
	var at:Vector3=road_at+Vector3.UP*(car.get_spawn_origin_height_m()+rise)
	car.global_transform=Transform3D(road_basis,at)
	car.set_meta("test_origin",at)
	car.resume_after_recovery(at)
	car.far_visual(false)
	return car
func try_hit(model:Dictionary, label:String, speed:float)->float:
	var car:=car_at(model,label,.08)
	if car==null:
		fail_if(false,label+" could not attach");return 0.
	var start:Vector3=car.position
	car.request_control(0.,0.,0.,false,0.)
	await ticks(28)
	var started:bool=car.observed().engine_running
	fail_if(car.observed().contact_count==4,label+" all four tires use native road support before the collision")
	print("NATIVE_POSE road=",observe_road," initial=",start," settled=",car.global_position," normal=",car.global_basis.y," wall=",wall.global_position)
	fail_if(started and car.paint_contact_marks().is_empty(),label+" normal settling / idle leaves paint untouched")
	car.linear_velocity=-road_basis.z*speed
	var marks:=PackedVector4Array()
	var samples:=0
	for i in 75:
		await physics_frame
		marks=car.paint_contact_marks()
		if not marks.is_empty():break
		samples+=1
	await process_frame
	var strength:=0.
	if marks.size()==4:
		strength=marks[0].w
	fail_if(started and car.observed().engine_running and car.observed().hold=="" and car.observed().fuel_ml>0,label+" impact does not disable engine, powertrain or fuel")
	if speed<1.6:
		fail_if(marks.is_empty() and finishes(car).is_empty(),label+" crawl contact leaves original materials unchanged")
	else:
		fail_if(strength>0. and marks[0].z< -1.25,label+" native forward hit localizes a front mark")
		fail_if(not finishes(car).is_empty(),label+" authored near paint receives material")
		for mark:ShaderMaterial in finishes(car):
			fail_if(mark.get_shader_parameter("impact_front")==marks[0],label+" near renderer gets corresponding strength and location")
		if not observe_road:
			car.freeze=true
			car.position=start
			car.basis=Basis.IDENTITY
			await take_png(car,label)
		car.far_visual(true)
		fail_if(not finishes(car).is_empty(),label+" far LOD retains impact paint")
		car.far_visual(false)
		fail_if(not finishes(car).is_empty() and car.paint_contact_marks()==marks,label+" regenerated near LOD retains exact mark")
	car.queue_free()
	await ticks(2)
	print("PAINT_TRIAL ",label," strength=",strength," samples=",samples," now=",marks)
	return strength
func run()->void:
	observe_road="--road" in OS.get_cmdline_user_args()
	root.size=Vector2i(640,384)
	if not capture.is_empty() and DisplayServer.get_name()!="headless":
		RenderingServer.render_loop_enabled=false
	bay=Node3D.new()
	root.add_child(bay)
	if observe_road:
		# Place the deterministic block on the same authored road as the
		# stock Solo touch handbrake trial. Terrain and route come from game.
		var g:Node
		if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
		await ticks(8)
		g=current_scene
		g.menu.find_child("SoloButton",true,false).pressed.emit()
		for i in 2200:
			if is_instance_valid(g.session) and g.mount_stage=="ready" and g.session.fleet.parking_ready:break
			await ticks(1)
		if not is_instance_valid(g.session) or g.mount_stage!="ready" or not g.session.fleet.parking_ready:
			fail_if(false,"genuine district Solo unavailable");quit(2);return
		authored_world=g.session.world
		# The game owns an independent World3D in its native-size viewport.
		# Merely setting the test coordinates in the root world yields freefall.
		bay.reparent(authored_world,true)
		fail_if(bay.get_world_3d()==authored_world.get_world_3d(),"fixture obstacle shares the authentic district physics space")
		var a:=Vector2(-194.05,438.36);var b:=Vector2(-212.54,341.54)
		var dir:=(b-a).normalized()
		var xz:=(a+b)*.5-dir*20.
		road_at=Vector3(xz.x,authored_world.visit_floor_at(xz.x,xz.y),xz.y)
		road_basis=Basis.looking_at(Vector3(dir.x,0.,dir.y))
		var foot:=road_at+road_basis.x*3.5
		foot.y=authored_world.visit_floor_at(foot.x,foot.z)+.08
		g.session.visitor.global_position=foot
		g.session.visitor.last_safe_position=foot
		g.session.visitor.reset_motion()
		g.session._last_focus=road_at
		authored_world.set_visit_focus.call_deferred(road_at)
		await ticks(22)
		var stop:Vector3=road_at-road_basis.z*2.66
		var space:PhysicsDirectSpaceState3D=authored_world.get_world_3d().direct_space_state
		var supports: Array[Vector3]=[road_at,stop]
		for j in 2:
			var ground:=PhysicsRayQueryParameters3D.create(supports[j]+Vector3.UP*2.,supports[j]-Vector3.UP*2.,1)
			var hit:Dictionary=space.intersect_ray(ground)
			if hit.is_empty():
				fail_if(false,"actual loaded road support missing "+str(supports[j]));quit(2);return
			supports[j]=hit.position
		road_at=supports[0];stop=supports[1]
		stop.y+=.62
		wall=build_obstacle("ControlledRoadBlock",bay.to_local(stop),Vector3(4.,1.2,.30))
		wall.global_basis=road_basis # Match the actual authored scenery layer.
	else:
		build_obstacle("RoadBed",Vector3(0,-.5,0),Vector3(32,1,40))
		wall=build_obstacle("ControlledRoadBlock",Vector3(0,.62,-2.66),Vector3(4.,1.2,.30))
		wall.collision_layer=4
		if not capture.is_empty():
			var light:=DirectionalLight3D.new()
			light.rotation_degrees=Vector3(-49,-35,0)
			light.light_energy=1.2
			bay.add_child(light)
			var world_env:=WorldEnvironment.new()
			world_env.environment=Environment.new()
			world_env.environment.background_mode=Environment.BG_COLOR
			world_env.environment.background_color=Color("#242a33")
			world_env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
			world_env.environment.ambient_light_color=Color("#dfe4ee")
			world_env.environment.ambient_light_energy=.45
			bay.add_child(world_env)
			camera=Camera3D.new()
			camera.fov=39.
			bay.add_child(camera)
			camera.make_current()
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://game/yozgand/district_fleet_roster.json"))
	for i in [0,2]:
		var row:Dictionary=catalog.vehicles[i]
		var label:String="astra" if i==0 else "corolla"
		if not observe_road and not capture.is_empty():
			var clean:=car_at(row,label+"_clean",.08)
			clean.freeze=true
			await take_png(clean,label+"_clean")
			clean.queue_free()
			await ticks(2)
		await try_hit(row,label+"_crawl",.75)
		var moderate:=await try_hit(row,label+"_moderate",3.1)
		var hard:=await try_hit(row,label+"_heavy",8.0)
		fail_if(moderate>.05 and hard>moderate+.20,label+" more impact gives visibly stronger finish input")
	print("VEHICLE_PAINT_IMPACT ",total-failed,"/",total," authored_road=",observe_road)
	quit(0 if failed==0 else 1)
