extends SceneTree
## Assembled-world route smoke and native callback pressure, with real input.
## No Android/GPU/presentation timing. Uses only disposable user:// storage.
const Scene=preload("res://game/main.tscn")
const WorldLayout=preload("res://game/rural_layout.gd")
const FORMAT="orom-native-world-route-v1"
const ROUTE_ID="bogiston_main_road_760_802_v1"
const ROUTE_POINTS=[Vector2(-250,760),Vector2(-250,780),Vector2(-250,802)]
const MIN_DISTANCE_METRES=41.0
const STARTUP_LIMIT_MS=30000
const LOADING_LIMIT_MS=30000
const MOTION_LIMIT_MS=45000
const MAX_INTERVALS=4096
const SOURCE_PATHS=["project.godot","game/main.tscn","game/main.gd","game/player.gd","game/rural_layout.gd","game/rural_world.gd","game/world_stream.gd","game/rural_fauna.gd","game/living_world.gd","qa/world_route_native_test.gd"]
var game:Node3D
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var intervals:=PackedFloat64Array()
var prior_process_usec:=0
var started:=0
var motion_started:=0
var collect:=false
var interval_overflow:=false
var next_sample_ms:=0
var main_enter_ms:=0
var coast_ready_ms:=0
var village_ready_ms:=0
var motion_ms:=0
var movement:Dictionary={}
var settings:Dictionary={}
var initial_source:Dictionary={}

func _initialize()->void:run.call_deferred()

func hashes()->Dictionary:
	# Bind extra new-area scripts/definitions implicitly through the verified
	# selected Git tree as well as these direct product files.
	var result:Dictionary={}
	for path:String in SOURCE_PATHS:result[path]=FileAccess.get_sha256("res://"+path)
	return result

func require_row(label:String,ok:bool,detail:Variant=null)->bool:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
	return ok

func scratch_is_fresh()->bool:
	var sandbox:String=OS.get_environment("OROM_ROUTE_FRESH_HOME").simplify_path().trim_suffix("/")
	var data_dir:String=ProjectSettings.globalize_path("user://").simplify_path()
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path().trim_suffix("/")
	if sandbox.is_empty() or not sandbox.is_absolute_path() or sandbox!=xdg or not data_dir.begins_with(sandbox+"/"):return false
	if not DirAccess.get_files_at("user://").is_empty():return false
	for name:String in DirAccess.get_directories_at("user://"):
		if name!="logs":return false
	return true

func push_key(code:Key,pressed:bool)->void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func marked_position(point:Vector2)->Vector3:
	return Vector3(point.x,WorldLayout.walk_height(point.x,point.y)+0.025,point.y)

func elapsed()->int:return Time.get_ticks_msec()-started

func _capture_process()->void:
	if not collect:return
	var now:=Time.get_ticks_usec()
	if prior_process_usec>0:
		if intervals.size()<MAX_INTERVALS:intervals.append(float(now-prior_process_usec)/1000.0)
		else:interval_overflow=true
	prior_process_usec=now

func snapshot(phase:String)->void:
	var stream:Dictionary=game.world_stream.diagnostics()
	var content:Dictionary=game.rural_world.diagnostics()
	samples.append({"phase":phase,"wall_ms":elapsed(),"motion_ms":Time.get_ticks_msec()-motion_started if motion_started>0 else 0,
		"engine_static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"active_3d_physics":int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		"resident_cells":stream.resident_cells,"physics_cells":stream.physics_cells,
		"worker":stream.worker_active,"finalizing":stream.finalizing,"queued_cells":stream.queued_cells,
		"queued_unloads":stream.queued_unloads,"estimated_stream_arrays":stream.estimated_array_bytes,
		"loaded":stream.loaded,"unloaded":stream.unloaded,"content_sites":content.sites_loaded,
		"decor_cells":content.decor_cells,"decor_pending":content.decor_pending,
		"decor_worker_active":content.get("decor_worker_active",null)})

func stage_ready(at:Vector3,site:String)->bool:
	var stream:Dictionary=game.world_stream.diagnostics()
	var content:Dictionary=game.rural_world.diagnostics()
	return stream.backdrop_ready and game.world_stream.is_area_ready(at,8.0) and (site.is_empty() or site in content.sites_loaded)

func wait_stage(at:Vector3,site:String,limit_ms:int)->bool:
	var begin:=Time.get_ticks_msec()
	var next_poll:=begin
	while Time.get_ticks_msec()-begin<limit_ms:
		await process_frame
		var now:=Time.get_ticks_msec()
		if now>=next_poll:
			if stage_ready(at,site):return true
			next_poll=now+100
	return false

func run()->void:
	started=Time.get_ticks_msec()
	initial_source=hashes()
	var xdg:bool=scratch_is_fresh()
	if not require_row("empty declared disposable user directory",xdg):quit(2);return
	if not require_row("critical product files and fixture are hash-bound",initial_source.values().all(func(x):return str(x).length()==64)):
		quit(2);return
	root.size=Vector2i(1280,720)
	game=Scene.instantiate()
	# Keep ordinary audio, AI, autosave, weather and physics alive; do not use
	# inspection, smoke mode, fixed-FPS or artificial world advance.
	root.add_child(game)
	main_enter_ms=elapsed()
	if not require_row("ordinary product scene initialized",game.initialized and not game.inspection and not game.smoke_test):
		await finish();return
	settings={"frame_cap":Engine.max_fps,"quality":game.settings.quality,"adaptive":game.settings.adaptive,
		"physics_ticks_per_second":Engine.physics_ticks_per_second,
		"viewport":[int(root.get_visible_rect().size.x),int(root.get_visible_rect().size.y)]}
	snapshot("ordinary_main_enter")
	if not require_row("ordinary coast spawn has native area",await wait_stage(game.player.global_position,"",STARTUP_LIMIT_MS)):
		await finish();return
	coast_ready_ms=elapsed()
	snapshot("coast_ready")
	var player:CharacterBody3D=game.player
	# The only deliberate position edit, required to isolate an existing
	# village route rather than replay the already-verified shore crossing.
	player.enabled=false
	player.set_physics_process(false)
	player.global_position=marked_position(ROUTE_POINTS[0])
	player.reset_motion();game._update_rural_observers()
	var repositioned:=Time.get_ticks_msec()
	if not require_row("Bogiston startup has actual loaded site and native ground",await wait_stage(player.global_position,"bogiston",LOADING_LIMIT_MS)):
		await finish();return
	village_ready_ms=Time.get_ticks_msec()-repositioned
	player.enabled=true;player.set_physics_process(true)
	for i in 10:await physics_frame
	snapshot("village_ready")
	await walk_route(player)
	await finish()

func walk_route(player:CharacterBody3D)->void:
	var last:Vector3=player.global_position
	var start_position:Vector3=last
	var max_step:=0.0
	var travelled:=0.0
	var target:=1
	var floor_ticks:=0
	var ticks:=0
	var stayed_dry:=true
	var contact_hits:=0
	var contact_checks:=0
	var progress_at:=[]
	var cells_seen:Dictionary={}
	process_frame.connect(_capture_process)
	motion_started=Time.get_ticks_msec()
	next_sample_ms=motion_started+1000
	collect=true
	push_key(KEY_W,true)
	while Time.get_ticks_msec()-motion_started<MOTION_LIMIT_MS and target<ROUTE_POINTS.size():
		var at:Vector3=player.global_position
		var towards:=Vector3(ROUTE_POINTS[target].x-at.x,0,ROUTE_POINTS[target].y-at.z)
		if towards.length()<0.30:
			progress_at.append({"waypoint":target,"motion_ms":Time.get_ticks_msec()-motion_started,"x":at.x,"z":at.z})
			target+=1
			continue
		player.yaw=atan2(-towards.x,-towards.z)
		await physics_frame
		at=player.global_position
		max_step=maxf(max_step,at.distance_to(last))
		travelled+=Vector2(at.x-last.x,at.z-last.z).length()
		last=at;ticks+=1
		if player.is_on_floor():floor_ticks+=1
		stayed_dry=stayed_dry and not player.in_water and not player.swimming
		cells_seen[str(Vector2i(floori(at.x/64.0),floori(at.z/64.0)))]=true
		if ticks%30==0:
			contact_checks+=1
			var hit:=game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.25,at-Vector3.UP*.6,1))
			if not hit.is_empty() and player.is_on_floor():contact_hits+=1
		var now:=Time.get_ticks_msec()
		if now>=next_sample_ms:
			snapshot("walking");next_sample_ms=now+1000
	push_key(KEY_W,false)
	collect=false;process_frame.disconnect(_capture_process)
	motion_ms=Time.get_ticks_msec()-motion_started
	snapshot("walk_end")
	var floor_ratio:=float(floor_ticks)/maxi(1,ticks)
	movement={"target_xz":[ROUTE_POINTS[-1].x,ROUTE_POINTS[-1].y],"start_xz":[start_position.x,start_position.z],
		"end_xz":[last.x,last.z],"distance_metres":travelled,"max_step_metres":max_step,"ticks":ticks,
		"floor_ticks":floor_ticks,"floor_ratio":floor_ratio,"contact_hits":contact_hits,"contact_checks":contact_checks,
		"waypoints":progress_at,"cells_seen":cells_seen.keys(),"stayed_dry":stayed_dry}
	require_row("input-driven walk reaches two waypoints and crosses a terrain cell boundary",target==ROUTE_POINTS.size() and travelled>=MIN_DISTANCE_METRES and cells_seen.size()>=2,movement)
	require_row("native floor contacts without position snaps or unintended swimming",floor_ratio>=.96 and contact_checks>=10 and float(contact_hits)/maxi(1,contact_checks)>=.9 and max_step<.25 and stayed_dry)
	require_row("actual monotonic frame-loop sample remained bounded",intervals.size()>=90 and not interval_overflow)

static func percentile(sorted:PackedFloat64Array,rank:float)->float:
	return sorted[clampi(ceili(sorted.size()*rank)-1,0,sorted.size()-1)] if not sorted.is_empty() else 0.0

func finish()->void:
	var sorted:=intervals.duplicate();sorted.sort()
	var peaks:Dictionary={}
	for key:String in ["engine_static_bytes","nodes","resources","active_3d_physics","resident_cells","physics_cells","estimated_stream_arrays"]:
		var peak:=0
		for sample:Dictionary in samples:peak=maxi(peak,int(sample[key]))
		peaks[key]=peak
	var missed33:=0;var slow100:=0
	for interval in intervals:
		if interval>1000.0/30.0:missed33+=1
		if interval>100.0:slow100+=1
	var quit_ms:=elapsed()
	if is_instance_valid(game):
		if is_instance_valid(game.soundscape):
			var since:=Time.get_ticks_msec()
			game.soundscape.shutdown()
			while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()-since<1000:await process_frame
			require_row("soundscape playback retires",game.soundscape.playbacks_retired())
		game.queue_free()
	for i in 12:await process_frame
	var after:=hashes()
	require_row("declared placement/route sources unchanged",initial_source==after)
	var passed:=checks.all(func(row):return row.passed)
	var report:={"schema":FORMAT,"route_id":ROUTE_ID,"passed":passed,"engine":Engine.get_version_info(),
		"platform":OS.get_name(),"architecture":Engine.get_architecture_name(),"display":DisplayServer.get_name(),
		"render_method_configured":RenderingServer.get_current_rendering_method(),"audio_driver":AudioServer.get_driver_name(),
		"scope":"Actual assembled scene/terrain/WorldSave/NPC/audio code and shipped movement on Linux; headless process-frame timing is not GPU completion, display cadence, Android or A35 performance. No skipped frame stalls.",
		"settings":settings,"source_before":initial_source,"source_after":after,"main_enter_ms":main_enter_ms,
		"coast_ready_wall_ms":coast_ready_ms,"village_relocation_ready_ms":village_ready_ms,"motion_wall_ms":motion_ms,"wall_ms":quit_ms,
		"movement":movement,"process_frame_loop":{"frame_samples":intervals.size(),"p50_ms":percentile(sorted,.50),
		"p95_ms":percentile(sorted,.95),"p99_ms":percentile(sorted,.99),"over_33_333_ms":missed33,
		"over_100_ms":slow100,"raw_interval_ms":Array(intervals),"overflow":interval_overflow},
		"engine_and_stream_memory_peaks":peaks,"samples":samples,"checks":checks}
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/world-route-native.json",FileAccess.WRITE)
	if file==null:quit(3);return
	file.store_string(JSON.stringify(report,"  "));file.close()
	print("OROM_NATIVE_WORLD_ROUTE_OK" if passed else "OROM_NATIVE_WORLD_ROUTE_FAILED")
	quit(0 if passed else 1)
