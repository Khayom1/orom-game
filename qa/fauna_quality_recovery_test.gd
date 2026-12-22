extends SceneTree
## A real transient collider interrupts the normal authority's direct route.
## Remove only that collider after the bounded search starts. Observe ordinary
## capsule motion and 5 Hz decisions; never call navigation/physics/animation
## methods directly or overwrite an animal after the initial placement.
## Removing this static cross-barrier models a temporary obstruction; it is
## not a replay of the same goat pair. The actual-main capture covers that case.
## Fixed60 is simulation cadence, not render/device performance evidence.
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
const IDS:=["pasture_01","pasture_02","pasture_03","pasture_04"]
const MAX_RESUME_TICKS:=2
var world:Node3D
var fauna:Node3D
var observer:Node3D
var blocker:StaticBody3D
var goat:CharacterBody3D
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var process_deltas:Array[float]=[]
var measuring:=false
var run_tag:=""
var schema:Array=[]
var stable_contract:=true
var goal_preserved:=true
var maximum_step:=0.0
var previous:Vector3
var destination:Vector3

func _initialize()->void:_run.call_deferred()
func _process(delta:float)->bool:
	if measuring:process_deltas.append(delta)
	return false
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func frame()->void:
	await physics_frame
func json_value(value:Variant)->Variant:
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Dictionary:
		var result:Dictionary={}
		for key in value:result[str(key)]=json_value(value[key])
		return result
	if value is Array:
		var result:Array=[]
		for item in value:result.append(json_value(item))
		return result
	return value
func terrain()->void:
	# Same sampled Layout/native triangle ground as the existing behavior gate.
	var vertices:=PackedVector3Array()
	for x in range(348,385):
		for z in range(1350,1397):
			var a:=Vector3(x,Layout.height(x,z),z);var b:=Vector3(x+1,Layout.height(x+1,z),z)
			var c:=Vector3(x,Layout.height(x,z+1),z+1);var d:=Vector3(x+1,Layout.height(x+1,z+1),z+1)
			vertices.append_array(PackedVector3Array([a,b,c,b,d,c]))
	var ground:=StaticBody3D.new();ground.collision_layer=1
	var collision:=CollisionShape3D.new();var mesh:=ConcavePolygonShape3D.new()
	mesh.set_faces(vertices);collision.shape=mesh;ground.add_child(collision);world.add_child(ground)

func observe(stage:String)->Dictionary:
	var captured:Dictionary=fauna.capture_state()
	stable_contract=stable_contract and int(captured.version)==1 and fauna.valid_state(captured) and fauna.bodies.size()==4 and not fauna._replica
	for i in fauna.records.size():
		var row:Dictionary=fauna.records[i];var keys:Array=row.keys();keys.sort()
		stable_contract=stable_contract and row.id==IDS[i] and int(row.index)==i and keys==schema[i] and (row.position as Vector3).is_finite()
	goal_preserved=goal_preserved and (goat.record.goal as Vector3).distance_to(destination)<.001
	maximum_step=maxf(maximum_step,previous.distance_to(goat.global_position));previous=goat.global_position
	var navigation:Dictionary=fauna.diagnostics().navigation.get("pasture_01",{})
	var value:={"stage":stage,"physics_frame":Engine.get_physics_frames(),"clock":fauna.clock,"manager_timer":fauna._timer,"position":goat.global_position,"velocity":goat.velocity,"goal":goat.record.goal,"arrived":goat.record.arrived,"on_floor":goat.is_on_floor(),"collision_layer":goat.collision_layer,"collision_mask":goat.collision_mask,"navigation":navigation}
	observations.append(value)
	return value

func _run()->void:
	Engine.max_fps=0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):run_tag=argument.get_slice("=",1)
	for i in run_tag.length():
		var code:=run_tag.unicode_at(i)
		if not ((code>=48 and code<=57) or (code>=65 and code<=90) or (code>=97 and code<=122) or code in [45,95]):
			push_error("Recovery QA run tag requires letters, digits, hyphen or underscore");quit(2);return
	world=Node3D.new();root.add_child(world);terrain()
	observer=Node3D.new();observer.position=Vector3(353,Layout.walk_height(353,1380),1380);world.add_child(observer)
	fauna=Fauna.new();world.add_child(fauna);fauna.setup(observer,null,null)
	fauna.apply_conditions({"hour":12.0,"shelter":false,"rain":0.0,"wind":.2})
	var state:Dictionary=fauna.default_state()
	for row:Dictionary in state.goats:
		row.position=fauna.ground(Vector3(365,0,1380) if row.index==0 else Vector3(376+(row.index%2)*3,0,1383+row.index*3))
		row.goal=row.position;row.velocity=Vector3.ZERO;row.state="rest";row.arrived=true
		row.until=180.0;row.thirst=.2;row.fatigue=.3
	check("disclosed placement retains the original valid four-ID v1 state",fauna.restore_state(state))
	blocker=StaticBody3D.new();blocker.collision_layer=1
	blocker.position=Vector3(365,Layout.walk_height(365,1379.1)+.8,1379.1)
	var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(1.3,1.6,.25);collision.shape=box;blocker.add_child(collision);world.add_child(blocker)
	for i in 35:await frame()
	goat=fauna.bodies.get("pasture_01")
	var native:bool=goat!=null and fauna.bodies.size()==4
	for body in fauna.bodies.values():native=native and body.is_on_floor() and body.skeleton!=null and body.skeleton.get_bone_count()==15 and not body.replica and body.collision_layer==4 and body.collision_mask==(1|4|16)
	check("all four imported skins and unchanged native capsules settle normally",native)
	if goat==null:quit(2);return
	for row:Dictionary in fauna.records:
		var keys:Array=row.keys();keys.sort();schema.append(keys)
	destination=fauna.ground(Vector3(365,0,1376.0))
	fauna._set_goal(goat.record,"walk",destination,.25)
	previous=goat.global_position;measuring=true
	var began:Dictionary={}
	for i in 180:
		await frame()
		var sample:=observe("blocked")
		if bool(sample.navigation.get("searching",false)) and bool(sample.navigation.get("waiting",false)):
			began=sample;break
	check("the real obstruction starts a bounded waiting search before removal",not began.is_empty() and is_instance_valid(blocker) and not goat.record.arrived,began)
	var removed_clock:float=fauna.clock
	var removed_frame:=Engine.get_physics_frames()
	var released_at:=goat.global_position
	var previous_timer:float=fauna._timer
	var decisions:=0
	var resume:Dictionary={}
	# The only post-placement fixture mutation: delete the actual cross-barrier.
	# The animal, its goal, its colliders and the navigation helper stay untouched.
	blocker.queue_free()
	for i in 900:
		await frame()
		if fauna._timer<previous_timer-.000001:decisions+=1
		previous_timer=fauna._timer
		var sample:=observe("cleared")
		if resume.is_empty() and not is_instance_valid(blocker) and not bool(sample.navigation.get("waiting",true)) and Vector2(goat.velocity.x,goat.velocity.z).length()>.12 and Vector2(goat.global_position.x-released_at.x,goat.global_position.z-released_at.z).length()>.01:
			resume={"decision_ticks_after_removal":decisions,"clock_delta_s":fauna.clock-removed_clock,"physics_ticks_after_removal":Engine.get_physics_frames()-removed_frame,"position":goat.global_position,"velocity":goat.velocity,"navigation":sample.navigation}
		if goat.record.arrived:break
	measuring=false
	check("a cleared route resumes within two actual manager decision ticks",not resume.is_empty() and int(resume.get("decision_ticks_after_removal",1000))<=MAX_RESUME_TICKS,resume)
	check("ordinary capsule travel reaches the unchanged original goal",goat.record.arrived and goal_preserved and Vector2(goat.global_position.x-destination.x,goat.global_position.z-destination.z).length()<.23,{"arrived":goat.record.arrived,"goal_preserved":goal_preserved,"position":goat.global_position,"goal":destination})
	check("recovery retains continuous real collisions without an animal teleport",maximum_step<.08 and observations.all(func(sample):return sample.on_floor and sample.collision_layer==4 and sample.collision_mask==(1|4|16)),{"maximum_physics_step_m":maximum_step})
	check("recovery preserves authority, four identities and the exact v1 record fields",stable_contract,{"schema":schema,"state":fauna.capture_state()})
	var stats:Dictionary=fauna.diagnostics().navigation.get("pasture_01",{})
	check("recovery retains the existing global query, grid and active-job bounds",int(stats.get("peak_reserved_queries",1000))<=40 and int(stats.get("query_limit",0))==40 and int(stats.get("grid_cells",0))==169 and int(stats.get("active_job_limit",0))==1,stats)
	check("observed process steps use fixed60 simulation cadence",not process_deltas.is_empty() and process_deltas.all(func(delta):return absf(delta-1.0/60.0)<.00001),{"count":process_deltas.size(),"minimum":process_deltas.min(),"maximum":process_deltas.max()})
	fauna.shutdown_audio()
	var deadline:=Time.get_ticks_msec()+1000
	while not fauna.audio_retired() and Time.get_ticks_msec()<deadline:await process_frame
	check("native fauna audio retires before fixture teardown",fauna.audio_retired())
	var failed:int=checks.filter(func(item):return not item.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var path:="res://build/fauna-quality-recovery"+("-"+run_tag if not run_tag.is_empty() else "")+".json"
	var output:=FileAccess.open(path,FileAccess.WRITE)
	output.store_string(JSON.stringify(json_value({"checks":checks,"failed":failed,"observations":observations,"resume":resume,"removed_clock":removed_clock,"removed_physics_frame":removed_frame,"process_deltas":process_deltas,"engine":Engine.get_version_info(),"physics_ticks_per_second":Engine.physics_ticks_per_second,"scope":"Headless fixed60 native physics, real four imported goats and normal authority manager on disclosed Layout triangles. A real static cross-barrier is removed after an actual search begins. No post-placement animal/goal overwrite or direct navigation/physics/animation calls. No renderer/device timing or subjective audio claim."}),"  "));output.close()
	world.queue_free()
	for i in 12:await frame()
	print("OROM_FAUNA_QUALITY_RECOVERY_OK checks=",checks.size()," failures=",failed)
	quit(0 if failed==0 else 1)
