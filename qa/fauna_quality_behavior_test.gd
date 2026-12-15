extends SceneTree
## Disclosed placement fixtures, then ordinary production capsules/decisions.
## The stationary obstacle is the shipped SUV with its unchanged colliders.
## Headless physics/logic evidence; this is not rendering or phone performance.
const Fauna=preload("res://game/rural_fauna.gd")
const Vehicle=preload("res://game/vehicle.gd")
const Layout=preload("res://game/rural_layout.gd")
var world:Node3D
var fauna:Node3D
var observer:Node3D
var car:RigidBody3D
var checks:Array=[]
var trace:Array=[]

func _initialize() -> void:_run.call_deferred()

func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:await physics_frame

func terrain() -> void:
	var vertices:=PackedVector3Array()
	for x in range(348,385):
		for z in range(1350,1397):
			var a:=Vector3(x,Layout.height(x,z),z);var b:=Vector3(x+1,Layout.height(x+1,z),z)
			var c:=Vector3(x,Layout.height(x,z+1),z+1);var d:=Vector3(x+1,Layout.height(x+1,z+1),z+1)
			vertices.append_array(PackedVector3Array([a,b,c,b,d,c]))
	var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var mesh:=ConcavePolygonShape3D.new()
	mesh.set_faces(vertices);shape.shape=mesh;body.add_child(shape);world.add_child(body)

func block(at:Vector3,size:Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new();body.collision_layer=1;body.position=at
	var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;shape.shape=box
	body.add_child(shape);world.add_child(body)
	return body

func fixture(at:=Vector3(365,0,1380)) -> void:
	var state:Dictionary=fauna.default_state();state.clock=0.0
	for row:Dictionary in state.goats:
		row.position=fauna.ground(at if row.index==0 else Vector3(376+(row.index%2)*3,0,1383+row.index*3))
		row.goal=row.position;row.velocity=Vector3.ZERO;row.state="rest";row.arrived=true
		row.until=180.0;row.thirst=.2;row.fatigue=.3
	check("placement fixture remains valid v1 state",fauna.restore_state(state))
	await frames(30)

func follow(label:String,goal:Vector3,maximum_frames:int) -> Dictionary:
	var goat:CharacterBody3D=fauna.bodies.pasture_01
	var before:=goat.global_position;var previous:=before
	var peak_step:=0.0;var lateral:=0.0;var preserved:=true;var ticks:=0
	for frame in maximum_frames:
		await physics_frame;ticks+=1
		peak_step=maxf(peak_step,previous.distance_to(goat.global_position));previous=goat.global_position
		lateral=maxf(lateral,absf(goat.global_position.x-before.x))
		preserved=preserved and (goat.record.goal as Vector3).distance_to(goal)<.001
		if frame%30==0:trace.append({"phase":label,"tick":frame,"position":goat.global_position,"goal":goat.record.goal,"arrived":goat.record.arrived,"navigation":fauna.diagnostics().navigation})
		if goat.record.arrived:break
	return {"arrived":goat.record.arrived,"goal_preserved":preserved,"peak_step_m":peak_step,"lateral_m":lateral,"ticks":ticks,"position":goat.global_position,"navigation":fauna.diagnostics().navigation}

func _run() -> void:
	Engine.max_fps=0
	world=Node3D.new();root.add_child(world);terrain()
	observer=Node3D.new();observer.position=Vector3(353,Layout.walk_height(353,1380),1380);world.add_child(observer)
	fauna=Fauna.new();fauna.visuals_enabled=false;world.add_child(fauna);fauna.setup(observer,null,null)
	fauna.apply_conditions({"hour":12.0,"shelter":false,"rain":0.0,"wind":.2})
	car=Vehicle.new();car.audio_enabled=false
	car.configure(func(x:float,z:float):return Layout.walk_height(x,z))
	car.position=Vector3(365,Layout.walk_height(365,1374)+1.1,1374);world.add_child(car)
	await frames(210)
	check("shipped SUV is physically parked before animal movement",car.movement_speed()<.15,{"speed_mps":car.movement_speed(),"position":car.global_position,"colliders":car.get_child_count()})
	await fixture()
	var goal:Vector3=fauna.ground(Vector3(365,0,1367.8))
	fauna._set_goal(fauna.records[0],"walk",goal,.4)
	var detour:Dictionary=await follow("parked-suv",goal,3600)
	check("goat detours around the actual SUV and reaches its original goal",detour.arrived and detour.goal_preserved and detour.lateral_m>1.1,detour)
	check("detour retains real bounded movement without a position jump",detour.peak_step_m<.08,detour.peak_step_m)
	var stats:Dictionary=fauna.diagnostics().navigation.get("pasture_01",{})
	check("bounded planner actually supplied a physical detour",int(stats.get("detours",0))>0 and int(stats.get("peak_reserved_queries",1000))<=int(stats.get("query_limit",0)),stats)
	car.queue_free();await frames(12)
	# A genuinely blocked narrow lane cannot be bypassed within the local grid.
	# Keep the original goal, wait physically, then remove only its cross-barrier.
	var walls:Array=[]
	for x in [364.3,365.7]:walls.append(block(Vector3(x,Layout.walk_height(x,1375)+.8,1375),Vector3(.18,1.6,22)))
	var barrier:=block(Vector3(365,Layout.walk_height(365,1374)+.8,1374),Vector3(4,1.6,.25))
	await fixture()
	fauna._set_goal(fauna.records[0],"walk",goal,.25)
	await frames(620)
	var row:Dictionary=fauna.records[0]
	var held:bool=(row.goal as Vector3).distance_to(goal)<.001 and not row.arrived
	check("blocked lane waits without discarding its expired travelling goal",held and (row.position as Vector3).z>1374.3,fauna.diagnostics())
	barrier.queue_free();await frames(5)
	var reopened:Dictionary=await follow("lane-reopened",goal,2100)
	check("removing the barrier resumes travel to the same goal",reopened.arrived and reopened.goal_preserved,reopened)
	for wall in walls:wall.queue_free()
	await frames(5)
	observer.position=Vector3(0,7,20);fauna.set_observers([observer.position]);await frames(25)
	check("all four near bodies retire before far logical checks",fauna.bodies.is_empty() and fauna._refuge==null)
	var far:Dictionary=fauna.default_state();far.clock=10.0
	for animal:Dictionary in far.goats:animal.until=160.0;animal.state="rest";animal.goal=animal.position
	var bank:Vector3=fauna.drink_point(0)
	far.goats[0].position=bank;far.goats[0].goal=fauna.ground(bank+Vector3(7,0,0));far.goats[0].state="walk";far.goats[0].arrived=false;far.goats[0].until=10.1
	check("cross-channel far fixture validates without new schema fields",fauna.restore_state(far))
	var dry:=true
	for i in 60:
		fauna._physics_process(.21)
		var at:Vector3=fauna.records[0].position
		var water:=Layout.water_height(at.x,at.z)
		dry=dry and (not is_finite(water) or Layout.walk_height(at.x,at.z)>water+.03)
	check("far logical travel cannot walk through the water channel",dry and not fauna.records[0].arrived and (fauna.records[0].goal as Vector3).distance_to(far.goats[0].goal)<.001,fauna.records[0])
	fauna.apply_conditions({"hour":22.0,"shelter":false,"rain":0.0,"wind":.2})
	fauna._physics_process(.21)
	var night:=true
	for animal:Dictionary in fauna.records:night=night and animal.state=="shelter" and (animal.goal as Vector3).distance_to(fauna.shelter_point(animal.index))<.001
	check("night chooses each stable animal's own refuge place",night)
	# Start away from water so the test isolates arithmetic refuge entry/post clearance.
	var shelter:Dictionary=fauna.default_state();shelter.clock=50.0
	for animal:Dictionary in shelter.goats:
		animal.position=fauna.ground(Vector3(374+animal.index*.9,0,1381+animal.index))
		animal.goal=fauna.shelter_point(animal.index);animal.state="shelter";animal.arrived=false;animal.until=50.1
	check("far refuge fixture validates",fauna.restore_state(shelter))
	var post_clear:=true
	for i in 260:
		fauna._physics_process(.21)
		for animal:Dictionary in fauna.records:
			for x in [-2.0,2.0]:
				for z in [-2.0,2.0]:post_clear=post_clear and Vector2(animal.position.x-fauna.REFUGE.x-x,animal.position.z-fauna.REFUGE.y-z).length()>=.40
	var rested:=true
	for animal:Dictionary in fauna.records:rested=rested and animal.arrived and animal.state=="shelter"
	check("far refuge travel uses the opening and retains all four destinations",rested and post_clear,fauna.capture_state())
	check("arrival creates a real dwell interval and recovers fatigue",float(fauna.records[0].fatigue)<.15 and float(fauna.records[0].until)>fauna.clock)
	fauna.apply_conditions({"hour":12.0,"shelter":false,"rain":.6,"wind":.2})
	fauna._physics_process(.21)
	check("rain retains refuge even when the aggregate shelter flag is absent",fauna.records.all(func(animal:Dictionary):return animal.state=="shelter"))
	fauna.apply_conditions({"hour":12.0,"shelter":false,"rain":0.0,"wind":.2})
	fauna._physics_process(.21)
	check("daytime clearing releases night shelter into normal needs decisions",fauna.records.all(func(animal:Dictionary):return animal.state!="shelter"))
	var before:Dictionary=fauna.capture_state()
	observer.position=fauna.ground(Vector3(353,0,1378));fauna.set_observers([observer.position]);await frames(25)
	check("far to near keeps exactly the same four IDs and bounded positions",fauna.bodies.size()==4 and fauna.valid_state(fauna.capture_state()) and fauna.records[0].position.distance_to(before.goats[0].position)<.8,fauna.diagnostics())
	var goat:CharacterBody3D=fauna.bodies.pasture_01
	fauna._flee(goat.record,goat.global_position)
	check("coincident person/animal reaction has a finite nonzero escape goal",(goat.record.goal as Vector3).is_finite() and (goat.record.goal as Vector3).distance_to(goat.global_position)>1.0)
	# Fixed simulation frames can outrun the native audio mixing thread.
	# Stop through the public lifecycle API, then observe actual weakref
	# retirement on a monotonic wall deadline before freeing this fixture.
	fauna.shutdown_audio()
	var retirement_deadline:=Time.get_ticks_msec()+1000
	while not fauna.audio_retired() and Time.get_ticks_msec()<retirement_deadline:await process_frame
	check("actual audio playbacks retire before accelerated fixture teardown",fauna.audio_retired())
	var failed:int=checks.filter(func(item):return not item.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var report:=FileAccess.open("res://build/fauna-quality-behavior.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks":checks,"failed":failed,"trace":trace,"scope":"Native physics and logical simulation. Fixture positions explicitly assigned; shipped goat capsules/SUV, dry land and unchanged v1 state. Visual meshes disabled only for this behavioral gate. No device FPS or audio claim."},"  "));report.close()
	world.queue_free();await frames(12)
	print("OROM_FAUNA_QUALITY_BEHAVIOR_OK checks=",checks.size()," failures=",failed)
	quit(0 if failed==0 else 1)
