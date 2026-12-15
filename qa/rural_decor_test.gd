extends SceneTree
## Native decor timing and retained-output regression; no device FPS claim.
const World=preload("res://game/rural_world.gd")
const Reference=preload("res://qa/fixtures/rural_decor_sync_reference.gd")
const Climate=preload("res://game/climate.gd")
const KEYS=[Vector2i(-7,11),Vector2i(-4,12),Vector2i(4,23),Vector2i(6,21),Vector2i(-8,16),Vector2i(7,27)]
var checks:Array[Dictionary]=[]
var measurements:Array[Dictionary]=[]
var world:Node3D
var scene:Node3D
var player:CharacterBody3D
var baseline:=false
var started:=0
var partial_exit_refs:Array[WeakRef]=[]

func _initialize() -> void:
	started=Time.get_ticks_msec()
	baseline="--baseline" in OS.get_cmdline_user_args()
	run.call_deferred()

func check(ok:bool,label:String,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frame() -> void:
	await process_frame
	await physics_frame

func transform_values(value:Transform3D) -> Array:
	var result:Array=[]
	for vector:Vector3 in [value.basis.x,value.basis.y,value.basis.z,value.origin]:
		for number:float in [vector.x,vector.y,vector.z]:result.append(snappedf(number,.00001))
	return result

func fingerprint(node:Node3D) -> Dictionary:
	var data:Array=[]
	var tree_count:=0
	var grass_count:=0
	var colliders:=0
	for child:Node in node.get_children():
		if child is MultiMeshInstance3D:
			var positions:Array=[]
			for i in child.multimesh.instance_count:positions.append(transform_values(child.multimesh.get_instance_transform(i)))
			data.append({"name":String(child.name),"transforms":positions,"begin":child.visibility_range_begin,"end":child.visibility_range_end,"margin":child.visibility_range_end_margin,"shadow":child.cast_shadow})
			if child.name=="TreeLOD0_0":tree_count=positions.size()
			if child.name=="Groundcover":grass_count=positions.size()
		if child is StaticBody3D:
			var shapes:Array=[]
			for shape:CollisionShape3D in child.get_children():
				shapes.append({"transform":transform_values(shape.transform),"size":str(shape.shape.size)})
			data.append({"collision_layer":child.collision_layer,"shapes":shapes})
			colliders=shapes.size()
	var bytes:=JSON.stringify(data).to_utf8_buffer()
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(bytes)
	return {"sha256":hash.finish().hex_encode(),"trees":tree_count,"grass":grass_count,"colliders":colliders,"children":node.get_child_count()}

func run() -> void:
	Engine.max_fps=0
	scene=Node3D.new();root.add_child(scene)
	player=CharacterBody3D.new();scene.add_child(player)
	world=(Reference if baseline else World).new();scene.add_child(world);world.setup(player,Climate.new(),null);world.set_process(false)
	await frame()
	for key:Vector2i in KEYS:
		var at:=Vector3((key.x+.5)*world.DECOR_SIZE,0,(key.y+.5)*world.DECOR_SIZE)
		world.observers.clear();world.observers.append(at)
		var start:=Time.get_ticks_usec()
		world._build_decor(key)
		var peak:=Time.get_ticks_usec()-start
		var total:=peak
		var frames:=0
		var durations:Array[float]=[peak/1000.0]
		if not baseline:
			while not world._decor.has(key) and frames<200:
				start=Time.get_ticks_usec();world._advance_decor()
				var elapsed:=Time.get_ticks_usec()-start
				peak=maxi(peak,elapsed);total+=elapsed;frames+=1;durations.append(elapsed/1000.0)
				await frame()
		var result:Dictionary=fingerprint(world._decor[key]) if world._decor.has(key) else {}
		durations.sort()
		measurements.append({"key":[key.x,key.y],"fingerprint":result,"main_peak_ms":peak/1000.0,"main_p95_ms":durations[mini(durations.size()-1,ceili(durations.size()*.95)-1)],"main_total_ms":total/1000.0,"frames":frames})
		check(not result.is_empty(),"Cell completes: "+str(key),measurements[-1])
	if not baseline:await regressions()
	var details:Dictionary=world.diagnostics()
	var owned:Array[WeakRef]=[]
	for instance:MultiMeshInstance3D in world.find_children("*","MultiMeshInstance3D",true,false):owned.append(weakref(instance.multimesh))
	scene.queue_free();await frame();await frame()
	check(owned.all(func(ref):return ref.get_ref()==null),"Generated instance resources retire with the world")
	if not baseline:check(partial_exit_refs.all(func(ref):return ref.get_ref()==null),"SceneTree exit frees an unfinished off-tree cell and native instance buffer")
	var result:={"passed":checks.all(func(row):return row.passed),"engine":Engine.get_version_info().string,"baseline":baseline,"elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"measurements":measurements,"checks":checks,"diagnostics":details,"layout_sha256":FileAccess.get_sha256("res://game/rural_layout.gd"),"scope":"Native headless cell construction timings; no GPU or Galaxy A35 frame-rate claim."}
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/rural-decor-"+("baseline" if baseline else "staged")+".json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("OROM_RURAL_DECOR_BASELINE_OK" if baseline and result.passed else ("OROM_RURAL_DECOR_OK" if result.passed else "OROM_RURAL_DECOR_FAILED"))
	quit(0 if result.passed else 1)

func regressions() -> void:
	var reference:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa/fixtures/rural_decor_937.json"))
	for i in measurements.size():
		var actual:Dictionary=measurements[i].fingerprint
		var expected:Dictionary=reference.cells[i].fingerprint
		var same:bool=str(actual.sha256)==str(expected.sha256)
		for key:String in ["trees","grass","colliders","children"]:same=same and int(actual[key])==int(expected[key])
		check(same,"Preserves original tree, grass, collider and LOD output: "+str(KEYS[i]),actual)
	check(measurements.all(func(row):return row.frames>1 and row.frames<200),"Every cell is constructed over multiple bounded frames")
	var physical:=true
	var trunk_hits:=0
	for key:Vector2i in KEYS:
		var node:Node3D=world._decor[key]
		var body:StaticBody3D=node.get_child(0)
		if body.get_child_count()==0:continue
		var shape:CollisionShape3D=body.get_child(0)
		var at:=shape.global_position
		var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*2.0,at+Vector3.UP,1)
		var hit:Dictionary=world.get_world_3d().direct_space_state.intersect_ray(ray)
		physical=physical and not hit.is_empty() and hit.collider==body and absf(hit.position.y-at.y-1.5)<.001
		trunk_hits+=1
	check(physical and trunk_hits>=4,"Completed tree trunks preserve real native collision",trunk_hits)
	world.observers.clear();world.observers.append(Vector3(0,1,7))
	world._update_decor();await frame();await frame()
	check(world._decor.is_empty(),"Unchanged distance threshold unloads completed cells")
	var key:=Vector2i(-7,11)
	var at:=Vector3((key.x+.5)*world.DECOR_SIZE,0,(key.y+.5)*world.DECOR_SIZE)
	world.observers.clear();world.observers.append(at)
	world._build_decor(key);world._advance_decor()
	check(not world._decor_job.is_empty() and not world._decor.has(key) and not world._decor_job.node.is_inside_tree(),"Partial construction is invisible and owns no active world collision")
	var first:WeakRef=weakref(world._decor_job.node)
	var cancelled:int=world._decor_cancelled
	world.observers.clear();world.observers.append(Vector3(0,1,7));world._advance_decor()
	check(world._decor_job.is_empty() and first.get_ref()==null and world._decor_cancelled==cancelled+1,"Observer movement cancels and frees partial sample construction")
	world.observers.clear();world.observers.append(at);world._build_decor(key)
	# Pause the actual step at a native allocation; excluded from timing.
	for i in 1000:
		if world._decor_job.has("multimesh"):break
		world._decor_step()
	var pending_refs:Array[WeakRef]=[weakref(world._decor_job.node),weakref(world._decor_job.multimesh)]
	world.observers.clear();world.observers.append(Vector3(0,1,7));world._advance_decor()
	check(world._decor_job.is_empty() and pending_refs.all(func(ref):return ref.get_ref()==null),"Cancellation releases a partially filled native instance buffer")
	world.observers.clear()
	for point:Vector3 in [Vector3(-576,0,480),Vector3(-128,0,480),Vector3(320,0,480),Vector3(576,0,928),Vector3(-576,0,1152),Vector3(-128,0,1152),Vector3(320,0,1536),Vector3(-512,0,1792)]:world.observers.append(point)
	var maximum:=0
	var capped:=true
	var deadline:=Time.get_ticks_msec()+45000
	var frames:=0
	while world._decor.size()<world.MAX_DECOR and Time.get_ticks_msec()<deadline:
		world._update_decor();world._advance_decor()
		var slots:int=world._decor.size()+(0 if world._decor_job.is_empty() else 1)
		maximum=maxi(maximum,slots);capped=capped and slots<=world.MAX_DECOR
		frames+=1;await process_frame
	check(capped and maximum==96 and world._decor.size()==96,"Actual eight-observer stress respects96 complete/partial cell slots",{"slots_peak":maximum,"completed":world._decor.size(),"frames":frames})
	world._build_decor(Vector2i(10,30))
	check(world._decor_job.is_empty(),"Full capacity cannot allocate an extra partial cell")
	var resources:Array[WeakRef]=[]
	for instance:MultiMeshInstance3D in world.find_children("*","MultiMeshInstance3D",true,false):resources.append(weakref(instance.multimesh))
	world.observers.clear();world.observers.append(Vector3(0,1,7))
	world._update_decor();await frame();await frame()
	check(world._decor.is_empty() and resources.all(func(ref):return ref.get_ref()==null),"All stress-instance resources retire after distant unload")
	world.observers.clear();world.observers.append(at)
	world._build_decor(key)
	for i in 1000:
		if world._decor_job.has("multimesh"):break
		world._decor_step()
	partial_exit_refs=[weakref(world._decor_job.node),weakref(world._decor_job.multimesh)]
