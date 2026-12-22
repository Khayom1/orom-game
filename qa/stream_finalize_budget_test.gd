extends SceneTree
## Real production worker/mesh/collision at a disclosed low process cadence.
## This measures streaming latency, not rendered or physical-phone FPS.
const Stream=preload("res://game/world_stream.gd")
const Rural=preload("res://game/rural_layout.gd")
const Shore=preload("res://game/shore.gd")
const SOURCE_PATHS=["game/world_stream.gd","game/rural_layout.gd","game/shore.gd","shaders/rural_terrain.gdshader","qa/stream_finalize_budget_test.gd"]
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var world:Node3D
var stream:Node3D
var premature:=false
var before:Dictionary={}
var completed:=false
var watchdog:Timer

func _initialize()->void:run.call_deferred()
func hashes()->Dictionary:
	var result:Dictionary={}
	for path in SOURCE_PATHS:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func check(label:String,value:bool,detail:Variant=null)->bool:
	checks.append({"test":label,"passed":value,"detail":detail})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))
	return value
func on_ready(cell:Vector2i,physical:bool)->void:
	if not physical:return
	var parts:Array[Rect2]=Stream.MeshBuilder.parts(stream._cell_rect(cell))
	if parts.is_empty():return
	var center:=parts[0].get_center()
	premature=premature or stream.is_ground_ready(Vector3(center.x,0,center.y))
func quiet(state:Dictionary)->bool:
	return state.backdrop_ready and state.queued_cells==0 and state.queued_unloads==0 and not state.worker_active and not state.finalizing
func geometry_hash()->String:
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
	var cells:Array=stream._cells.keys()
	cells.sort_custom(func(a,b):return a.x<b.x if a.x!=b.x else a.y<b.y)
	for cell in cells:
		var record:Dictionary=stream._cells[cell]
		digest.update(var_to_bytes([cell,record.lod,record.physics,record.visual.mesh.surface_get_arrays(0)]))
	digest.update(var_to_bytes(stream._backdrop.get_child(0).mesh.surface_get_arrays(0)))
	return digest.finish().hex_encode()
func inspect_support(at:Vector3)->Dictionary:
	var origin:=Vector3(at.x,Rural.height(at.x,at.z)+6,at.z)
	var ray:=PhysicsRayQueryParameters3D.create(origin,origin-Vector3.UP*12,1)
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
	return {"ready":stream.is_ground_ready(at),"hit":not hit.is_empty(),"native_y":hit.position.y if not hit.is_empty() else null}
func observe(label:String,at:Vector3)->bool:
	var begin:=Time.get_ticks_msec()
	var frames:=0
	var stable_at:=-1
	var peak_worker:=0
	var states:Array[Dictionary]=[]
	stream.set_observers([at])
	while Time.get_ticks_msec()-begin<90000:
		await process_frame
		frames+=1
		var state:Dictionary=stream.diagnostics()
		peak_worker=maxi(peak_worker,int(state.worker_peak))
		states.append({"elapsed_ms":Time.get_ticks_msec()-begin,"loaded":state.loaded,"jobs_completed":state.jobs_completed,"resident":state.resident_cells,"queued":state.queued_cells,"finalizing":state.finalizing,"worker_active":state.worker_active,"physics_cells":state.physics_cells})
		if quiet(state):
			if stable_at<0:stable_at=Time.get_ticks_msec()
			if Time.get_ticks_msec()-stable_at>=1500:break
		else:stable_at=-1
	var final:Dictionary=stream.diagnostics()
	var row:={"label":label,"observer":str(at),"process_frames":frames,"wall_ms":Time.get_ticks_msec()-begin,"process_cap":Engine.max_fps,"physics_ticks_per_second":Engine.physics_ticks_per_second,"stream":final,"samples":states}
	observations.append(row)
	var ready:=check(label+" completes its actual canonical region within90 seconds",quiet(final) and row.wall_ms<90000,final)
	check(label+" retains one worker and main-thread finalization",peak_worker==1 and not final.worker_was_main and not final.finalize_was_worker and final.last_error.is_empty())
	check(label+" keeps original full detail and physics capacity",final.max_cells==384 and final.max_physics_cells==240 and final.main_stage_budget_us==2000 and final.resident_cells>60 and final.resident_cells<=384 and final.physics_cells>0 and final.physics_cells<=240)
	check(label+" never publishes collision before the next physics step",not premature)
	if ready:
		await physics_frame
		var support:=inspect_support(at)
		check(label+" exposes an actual native terrain collider",support.ready and support.hit,support)
		row.geometry_sha256=geometry_hash()
	return ready
func run()->void:
	before=hashes()
	var started:=Time.get_ticks_msec()
	var old_cap:=Engine.max_fps
	Engine.max_fps=10
	watchdog=Timer.new();watchdog.one_shot=true;watchdog.wait_time=195.0
	root.add_child(watchdog)
	watchdog.timeout.connect(func():
		if not completed:push_error("Streaming cadence observer watchdog expired");quit(2))
	watchdog.start()
	world=Node3D.new();root.add_child(world)
	var material:=StandardMaterial3D.new();material.albedo_color=Color(.4,.5,.25)
	Shore.build_land(world,material)
	stream=Stream.new();world.add_child(stream);stream.configure(material)
	stream.chunk_ready.connect(on_ready)
	# These are exactly the two production regions from the render-budget
	# observer, with real original cell radii and no substitute height function.
	var first:=Vector3(64,Shore.height(64,38),38)
	var second:=Vector3(-250,Rural.height(-250,760),760)
	if await observe("coast-day-region",first):
		await observe("village-fog-region",second)
	stream.shutdown()
	check("shutdown joins the one worker and removes every owned cell",stream._thread==null and stream._cells.is_empty() and stream._final.is_empty() and stream._queue.is_empty())
	world.queue_free();await process_frame;await process_frame
	check("runtime and observer sources unchanged",hashes()==before)
	completed=true;watchdog.stop();watchdog.queue_free()
	await process_frame;await process_frame
	Engine.max_fps=old_cap
	var passed:=checks.all(func(row):return row.passed) and observations.size()==2
	var report:={"passed":passed,"checks":checks,"observations":observations,"source_before":before,"source_after":hashes(),"engine":Engine.get_version_info().string,"elapsed_wall_ms":Time.get_ticks_msec()-started,"scope":"Real production terrain worker/mesh/HeightMap/legacy collision and canonical coast-to-village observer transition at disclosed10FPS process cap; no fixed-fps or clock override, no forced ready/geometry/queue state. Isolated streaming latency and unchanged geometry; not full-main render cost, mobile FPS, AI or Android acceptance."}
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/stream-finalize-budget.json",FileAccess.WRITE)
	if file==null:push_error("Cannot preserve streaming cadence report");quit(2);return
	file.store_string(JSON.stringify(report,"\t"));file.close()
	print("OROM_STREAM_FINALIZE_BUDGET_OK" if passed else "OROM_STREAM_FINALIZE_BUDGET_FAILED")
	quit(0 if passed else 1)
