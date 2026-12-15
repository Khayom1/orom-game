extends SceneTree
## Identical focused four-goat scene for source-bound A/B measurements.
## This is not whole-game performance. Actual monotonic frame-post-draw
## intervals are recorded; MovieMaker/fixed-FPS runs are explicitly refused.
## Godot4.6 monitors can lag and count render passes, not unique asset triangles:
## https://docs.godotengine.org/en/4.6/classes/class_performance.html
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
const ENGINE_SHA256:="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
const WARMUP_FRAMES:=18
const SAMPLE_FRAMES:=60
const IDS:=["pasture_01","pasture_02","pasture_03","pasture_04"]
var world:Node3D
var fauna:Node3D
var observer:Node3D
var lens:Camera3D
var label:="after"
var run_tag:=""
var output_prefix:=""
var profile_phase:="loading"
var started_usec:=0
var checks:Array[Dictionary]=[]
var measurements:Array[Dictionary]=[]
var source_before:Dictionary={}
var engine_before:=""
var terrain_triangles:=0
var retiring:Array[WeakRef]=[]
var route_enabled:=false
var route_points:Dictionary={}
var route_cursor:Dictionary={}
var route_events:Array[Dictionary]=[]
var launch_proof:Dictionary={}
var launch_path:=""
var launch_sha:=""

func _initialize()->void:_run.call_deferred()

func valid_tag(value:String)->bool:
	if value.is_empty() or value.length()>48:return false
	for i in value.length():
		var code:=value.unicode_at(i)
		if not (code>=48 and code<=57) and not (code>=65 and code<=90) and not (code>=97 and code<=122) and code!=45 and code!=95:return false
	return true

func validate_launch()->bool:
	# Consumed engine flags are not present in OS.get_cmdline_args. Require
	# the strict process-boundary manifest instead of claiming their absence.
	launch_path=OS.get_environment("OROM_FAUNA_LAUNCH_MANIFEST");launch_sha=OS.get_environment("OROM_FAUNA_LAUNCH_SHA256")
	if launch_path.is_empty() or not FileAccess.file_exists(launch_path) or FileAccess.get_sha256(launch_path)!=launch_sha:return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(launch_path))
	if not parsed is Dictionary:return false
	launch_proof=parsed
	if launch_proof.get("schema")!=1 or launch_proof.get("mode")!="profile" or launch_proof.get("label")!=label or launch_proof.get("run")!=run_tag:return false
	if launch_proof.get("fixed_fps")!=null or launch_proof.get("engine_sha256")!=ENGINE_SHA256 or launch_proof.get("movie")!="" or not Engine.get_write_movie_path().is_empty():return false
	var args:Variant=launch_proof.get("native_argv")
	if not args is Array:return false
	for argument in args:
		if str(argument).begins_with("--fixed-fps") or str(argument).begins_with("--write-movie"):return false
	if not launch_proof.get("source_hashes") is Dictionary:return false
	for file in launch_proof.source_hashes:
		if FileAccess.get_sha256("res://"+str(file))!=launch_proof.source_hashes[file]:return false
	return true

func timing_preflight()->void:
	var deltas:Array[float]=[];var intervals:Array[float]=[];var previous:=Time.get_ticks_usec()
	for i in 8:
		await draw();var now:=Time.get_ticks_usec()
		deltas.append(root.get_process_delta_time());intervals.append(float(now-previous)/1000000.0);previous=now
	var okay:bool=intervals.all(func(seconds):return seconds>0.0 and is_finite(seconds)) and Engine.get_write_movie_path().is_empty()
	var file:=FileAccess.open(output_prefix+".json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"passed":okay,"preflight_only":true,"scope":"Launcher and eight native timing frames only; no performance acceptance.","process_deltas":deltas,"wall_intervals":intervals,"launch":launch_proof,"launch_sha256":launch_sha},"\t"));file.close()
	else:okay=false
	print("OROM_FAUNA_QUALITY_PREFLIGHT_OK" if okay else "OROM_FAUNA_QUALITY_PREFLIGHT_FAILED")
	quit(0 if okay else 1)

func progress()->void:
	if output_prefix.is_empty():return
	var file:=FileAccess.open(output_prefix+"-progress.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify(json_value({"complete":false,"label":label,"run":run_tag,"phase":profile_phase,"wall_seconds":float(Time.get_ticks_usec()-started_usec)/1000000.0,"checks":checks,"measurements":measurements,"source_hashes":source_before,"engine_sha256":engine_before}),"\t"))
		file.close()

func check(name:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":name,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))

func json_value(value:Variant)->Variant:
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Vector2:return [value.x,value.y]
	if value is float and not is_finite(value):return null
	if value is Dictionary:
		var result:Dictionary={}
		for key in value:result[str(key)]=json_value(value[key])
		return result
	if value is Array:
		var result:Array=[]
		for item in value:result.append(json_value(item))
		return result
	return value

func hashes()->Dictionary:
	var files:Array[String]=["qa/fauna_quality_profile.gd","game/rural_goat.gd","game/rural_fauna.gd","game/rural_layout.gd","game/model.gd","game/shore.gd","game/village_layout.gd","project.godot","assets/rural_fauna/goat.glb","assets/rural_fauna/manifest.json","assets/rural_fauna/provenance.json","assets/rural_fauna/LICENSE.txt","shaders/goat_coat.gdshader","shaders/goat_details.gdshader"]
	for folder in ["game","shaders"]:
		for name in DirAccess.get_files_at("res://"+folder):
			if name.begins_with("fauna_quality_") and not name.ends_with(".uid"):files.append(folder+"/"+name)
	if DirAccess.dir_exists_absolute("res://assets/audio/fauna"):
		for name in DirAccess.get_files_at("res://assets/audio/fauna"):
			if not name.ends_with(".import"):files.append("assets/audio/fauna/"+name)
	var result:Dictionary={}
	for file in files:
		if FileAccess.file_exists("res://"+file):result[file]=FileAccess.get_sha256("res://"+file)
	return result

func draw(count:=1)->void:
	for i in count:
		advance_routes()
		await process_frame
		await RenderingServer.frame_post_draw

func advance_routes()->void:
	if not route_enabled:return
	for row:Dictionary in fauna.records:
		if not row.arrived or not route_points.has(row.id):continue
		var cursor:int=(int(route_cursor[row.id])+1)%4
		route_cursor[row.id]=cursor
		var goal:Vector3=route_points[row.id][cursor]
		# A waypoint change requires an actual controller/logical arrival.
		# Keep repeated walking inside a fixed view and LOD distance envelope.
		fauna._set_goal(row,"walk",goal,300.0)
		if route_events.size()<200:route_events.append({"id":row.id,"clock":fauna.clock,"position":row.position,"next_goal":goal})

func audio_node()->Node:
	for child in fauna.get_children():
		var script:Script=child.get_script()
		if script!=null and script.resource_path=="res://game/fauna_quality_audio.gd":return child
	return null

func manager_audio_retired()->bool:
	if fauna.has_method("audio_retired"):return fauna.audio_retired()
	var sound:=audio_node()
	return sound==null or sound.playbacks_retired()

func terrain()->void:
	# Read the same unchanged Layout at the production near-stream 2m spacing.
	# The focused patch is explicitly not the full streaming implementation.
	var vertices:=PackedVector3Array();var normals:=PackedVector3Array()
	for x in range(342,385,2):
		for z in range(1358,1405,2):
			var a:=Vector3(x,Layout.height(x,z),z);var b:=Vector3(x+2,Layout.height(x+2,z),z)
			var c:=Vector3(x,Layout.height(x,z+2),z+2);var d:=Vector3(x+2,Layout.height(x+2,z+2),z+2)
			for point in [a,b,c,b,d,c]:vertices.append(point);normals.append(Layout.normal(point.x,point.z))
	terrain_triangles=vertices.size()/3
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material:=StandardMaterial3D.new();material.albedo_color=Color("737a48");material.roughness=.95
	var visible:=MeshInstance3D.new();visible.mesh=mesh;visible.material_override=material;world.add_child(visible)
	var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var collision:=ConcavePolygonShape3D.new()
	collision.set_faces(vertices);shape.shape=collision;body.add_child(shape);world.add_child(body)

func metrics()->Dictionary:
	var rows:Array[Dictionary]=[];var rays:=0;var solves:=0;var touchdowns:=0;var solve_total:=0;var solve_max:=0;var diagnostics_available:=0
	var pose_calls:=0;var contact_resets:=0;var rejected_landings:=0
	for body in fauna.bodies.values():
		var gait:Dictionary=body.gait_diagnostics() if body.has_method("gait_diagnostics") else {}
		if not gait.is_empty():diagnostics_available+=1
		rows.append({"id":body.record.id,"position":body.global_position,"goal":body.record.goal,"state":body.record.state,"on_floor":body.is_on_floor(),"visible":body.visible,"animation_throttle_timer_s":body.get("_animation_timer"),"gait":gait})
		rays+=int(gait.get("rays",0));solves+=int(gait.get("solves",0));touchdowns+=int(gait.get("touchdowns",0))
		solve_total+=int(gait.get("solve_usec",0));solve_max=maxi(solve_max,int(gait.get("solve_usec_max",0)))
		pose_calls+=int(gait.get("pose_calls",0));contact_resets+=int(gait.get("contact_resets",0));rejected_landings+=int(gait.get("rejected_landings",0))
	var sound:=audio_node()
	return {"process_seconds":Performance.get_monitor(Performance.TIME_PROCESS),"physics_process_seconds":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),"physics_active_objects":Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),"physics_collision_pairs":Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),"physics_islands":Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT),"physics_frames":Engine.get_physics_frames(),"process_frames":Engine.get_process_frames(),"render_frames":Engine.get_frames_drawn(),"fauna_clock":fauna.clock,"fauna":fauna.diagnostics(),"gait_totals":{"available":diagnostics_available>0,"diagnosed_bodies":diagnostics_available,"rays":rays,"solves":solves,"pose_calls":pose_calls,"contact_resets":contact_resets,"rejected_landings":rejected_landings,"touchdowns":touchdowns,"solve_total_usec":solve_total,"solve_max_usec":solve_max},"bodies":rows,"audio":sound.diagnostics() if sound!=null else {"available":false}}

func apply_fixture(walking:bool)->bool:
	route_enabled=false;route_points.clear();route_cursor.clear();route_events.clear()
	var state:Dictionary=fauna.default_state()
	for row:Dictionary in state.goats:
		var at:Vector3=row.position
		var points:Array[Vector3]=[]
		for offset in [Vector3(0,0,-2),Vector3(1,0,-2),Vector3(1,0,0),Vector3.ZERO]:points.append(fauna.ground(at+offset))
		route_points[row.id]=points;route_cursor[row.id]=0
		row.state="walk" if walking else "rest";row.goal=points[0] if walking else row.position
		row.arrived=not walking;row.velocity=Vector3.ZERO;row.yaw=0.0;row.until=300.0
		row.thirst=.20;row.hunger=.35;row.fatigue=.25
	var valid:bool=fauna.valid_state(state) and fauna.restore_state(state)
	check("profile fixture retains four valid identities",valid)
	route_enabled=walking
	return valid

func fixture_matches(walking:bool)->bool:
	if route_points.size()!=4 or fauna.records.size()!=4:return false
	for row:Dictionary in fauna.records:
		if not IDS.has(row.id) or not route_points.has(row.id) or route_points[row.id].size()!=4:return false
		if row.state!=("walk" if walking else "rest"):return false
		if walking and not route_points[row.id].has(row.goal):return false
		if not walking and not row.arrived:return false
	return true

func percentile(values:Array[float],fraction:float)->float:
	var sorted:=values.duplicate();sorted.sort()
	return sorted[clampi(ceili(float(sorted.size())*fraction)-1,0,sorted.size()-1)] if not sorted.is_empty() else 0.0

func sample(name:String,distance:float,walking:bool)->void:
	profile_phase=name;progress()
	observer.position=fauna.ground(Vector3(367+distance,0,1382))+Vector3.UP*1.5
	fauna.set_observers([observer.global_position])
	if not self.apply_fixture(walking):return
	var target:Vector3=fauna.ground(Vector3(367,0,1382))+Vector3.UP*.65
	lens.global_position=target+Vector3(6.5,2.6,7.2) if distance<16 else target+Vector3(24,10,24)
	lens.look_at(target);lens.make_current()
	var ready_started:=Time.get_ticks_msec();var ready:=false
	while Time.get_ticks_msec()-ready_started<10000:
		ready=fauna.bodies.is_empty() if distance>100 else (fauna.bodies.size()==4 and fauna.bodies.values().all(func(body):return body.is_on_floor()))
		if ready:break
		await draw()
	check(name+" reaches declared physical LOD",ready,{"distance":distance,"physical":fauna.bodies.size(),"wall_ms":Time.get_ticks_msec()-ready_started})
	if not ready:return
	var warmup_start:=Time.get_ticks_usec();var warmup_draws:=0
	while warmup_draws<WARMUP_FRAMES or Time.get_ticks_usec()-warmup_start<1000000:
		await draw();warmup_draws+=1
	var matches:=fixture_matches(walking)
	check(name+" actually has the declared four-ID rest/walk fixture and authored routes",matches,fauna.capture_state())
	if not matches:return
	var first:=metrics();var observations:Array[Dictionary]=[];var intervals:Array[float]=[]
	var start:=Time.get_ticks_usec();var previous:=start
	for i in SAMPLE_FRAMES:
		await draw()
		var now:=Time.get_ticks_usec();var interval:=float(now-previous)/1000.0;previous=now
		intervals.append(interval)
		var row:=metrics();row.frame=i;row.monotonic_usec=now;row.interval_ms=interval;row.actual_process_delta_seconds=root.get_process_delta_time();observations.append(row)
	var elapsed:=float(Time.get_ticks_usec()-start)/1000000.0
	var last:=metrics()
	check(name+" records finite positive monotonic rendered intervals",intervals.size()==SAMPLE_FRAMES and intervals.all(func(ms):return is_finite(ms) and ms>0))
	check(name+" retains its declared activity through the measured window",fixture_matches(walking))
	if walking:check(name+" exercises actual arrival-triggered route updates",not route_events.is_empty(),route_events)
	else:
		var drift:=0.0;var last_by_id:Dictionary={}
		for body:Dictionary in last.bodies:last_by_id[body.id]=body.position
		for body:Dictionary in first.bodies:
			if not last_by_id.has(body.id):drift=INF;break
			var a:Vector3=body.position;var b:Vector3=last_by_id[body.id]
			drift=maxf(drift,Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z)))
		check(name+" remains physically at rest during measurement",drift<.08,{"horizontal_drift_m":drift})
	var output:=output_prefix+"-"+name+".png"
	var saved:bool=root.get_texture().get_image().save_png(output)==OK
	check(name+" saves its original native frame",saved)
	var result:={"scenario":name,"observer":observer.global_position,"camera":lens.global_position,"camera_target":target,"camera_fov":lens.fov,"walking":walking,"warmup_frames":warmup_draws,"warmup_min_seconds":1.0,"sample_frames":SAMPLE_FRAMES,"elapsed_seconds":elapsed,"mean_observed_interval_ms":elapsed*1000.0/float(SAMPLE_FRAMES),"p50_ms":percentile(intervals,.50),"p95_ms":percentile(intervals,.95),"p99_ms":percentile(intervals,.99),"raw_frame_intervals_ms":intervals,"first":first,"last":last,"observations":observations,"authored_route_points":route_points.duplicate(true),"actual_arrival_goal_updates":route_events.duplicate(true),"picture":output,"picture_sha256":FileAccess.get_sha256(output) if saved else ""}
	measurements.append(result)
	progress()
	print("OROM_FAUNA_PROFILE_SAMPLE ",name," p50_ms=",result.p50_ms," p95_ms=",result.p95_ms," rendered_intervals=",intervals.size())

func _run()->void:
	if RenderingServer.get_current_rendering_method()!="mobile" or RenderingServer.get_current_rendering_driver_name()!="vulkan":
		push_error("Fauna comparison requires actual Mobile/Vulkan; a fallback backend is not accepted")
		quit(2);return
	started_usec=Time.get_ticks_usec()
	if DisplayServer.get_name()=="headless" or not Engine.get_write_movie_path().is_empty():
		push_error("Fauna profiling requires native rendered wall time without MovieMaker/fixed FPS");quit(2);return
	if OS.get_cmdline_user_args().has("--fauna-quality-before"):label="before"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):run_tag=argument.get_slice("=",1)
	if run_tag.is_empty():run_tag=str(int(Time.get_unix_time_from_system()*1000.0))
	if not valid_tag(run_tag):push_error("Fauna run tag must contain 1-48 ASCII letters, digits, dashes or underscores");quit(2);return
	output_prefix="res://build/fauna-quality-profile-"+label+"-"+run_tag
	if FileAccess.file_exists(output_prefix+".json") or FileAccess.file_exists(output_prefix+"-progress.json"):
		push_error("This profile run already has evidence; choose a new --fauna-quality-run tag");quit(2);return
	DirAccess.make_dir_recursive_absolute("res://build")
	var launched:=validate_launch()
	check("strict launcher proves profile argv has no fixed step or MovieMaker",launched)
	if not launched:
		push_error("Use python3 tools/fauna_quality_render.py profile --run <new-tag>; consumed engine flags cannot be validated through OS.get_cmdline_args")
		quit(2);return
	if OS.get_cmdline_user_args().has("--fauna-quality-preflight"):await timing_preflight();return
	engine_before=FileAccess.get_sha256(OS.get_executable_path());source_before=hashes()
	check("profile uses pinned official4.6.3 executable",engine_before==ENGINE_SHA256,engine_before)
	root.size=Vector2i(1280,720);root.scaling_3d_scale=.85;root.msaa_3d=Viewport.MSAA_DISABLED
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	world=Node3D.new();root.add_child(world);terrain()
	var environment:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("99b3bf")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("d6e5ef");env.ambient_light_energy=.42
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC;environment.environment=env;world.add_child(environment)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42,-35,0);sun.light_energy=1.4;sun.light_color=Color("ffedce")
	sun.shadow_enabled=true;sun.directional_shadow_max_distance=42.0;world.add_child(sun)
	observer=Node3D.new();observer.position=Vector3(360,80,1388);world.add_child(observer)
	fauna=Fauna.new();world.add_child(fauna);fauna.setup(observer,null,null)
	fauna.apply_conditions({"hour":12.0,"rain":0.0,"wind":.2,"shelter":false})
	lens=Camera3D.new();lens.near=.06;lens.fov=50.0;world.add_child(lens);lens.make_current()
	await sample("near-idle",7.0,false)
	await sample("near-walk",7.0,true)
	await sample("mid-walk",29.0,true)
	await sample("far-logical",130.0,true)
	route_enabled=false
	check("all four matching focused scenarios completed",measurements.size()==4)
	check("source and asset bytes remained unchanged",source_before==hashes())
	check("official engine remained unchanged",engine_before==FileAccess.get_sha256(OS.get_executable_path()))
	check("strict launch manifest stayed unchanged",FileAccess.get_sha256(launch_path)==launch_sha)
	var sound:=audio_node()
	var audio_end:Dictionary=sound.diagnostics() if sound!=null else {}
	for node in world.find_children("*","",true,false):
		if node.is_class("AudioStreamPlayer3D") or node.is_class("AudioStreamPlayer"):
			if node.has_stream_playback():retiring.append(weakref(node.get_stream_playback()))
	var fauna_retiring:=0
	if fauna.has_method("shutdown_audio"):fauna_retiring=fauna.shutdown_audio()
	elif sound!=null:fauna_retiring=sound.shutdown()
	for node in world.find_children("*","",true,false):
		if node.is_class("AudioStreamPlayer3D") or node.is_class("AudioStreamPlayer"):
			node.stream_paused=false;node.stop();node.stream=null
	var deadline:=Time.get_ticks_msec()+1000
	while Time.get_ticks_msec()<deadline and (not retiring.all(func(value):return value.get_ref()==null) or not manager_audio_retired()):await draw()
	check("profile audio retires before world teardown",retiring.all(func(value):return value.get_ref()==null) and manager_audio_retired(),{"fauna_owner_retiring":fauna_retiring,"manager_audio_retired":manager_audio_retired()})
	var asset_manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/rural_fauna/manifest.json"))
	var report:={"passed":checks.all(func(row):return row.passed),"label":label,"source_commit_supplied_by_runner":OS.get_environment("OROM_FAUNA_SOURCE_COMMIT"),"engine":Engine.get_version_info(),"engine_sha256":engine_before,"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"adapter_api":RenderingServer.get_video_adapter_api_version(),"display":DisplayServer.get_name(),"platform":OS.get_name(),"resolution":[1280,720],"scale":root.scaling_3d_scale,"frame_cap":Engine.max_fps,"vsync_request":"disabled","physics_engine_setting":ProjectSettings.get_setting("physics/3d/physics_engine","DEFAULT"),"direct_space_class":world.get_world_3d().direct_space_state.get_class(),"physics_ticks_per_second":Engine.physics_ticks_per_second,"terrain_triangles":terrain_triangles,"asset_manifest":asset_manifest,"source_hashes":source_before,"checks":checks,"samples":measurements,"audio_end":audio_end,"monitor_limits":"Performance primitives include passes/indices and are not unique asset triangles. Some Performance monitors lag by up to one second or are debug-only. Gait counters are unavailable on the baseline; diagnosed_bodies distinguishes that from measured zero.","scope":"Focused original four IDs on the same 2 m sampled Layout patch. Identical camera/light/observer/conditions/mesh patch and seeded waypoint routes per scenario. Goal changes require actual arrivals. Normal physics/AI/animation/audio remain active; no whole-world main, autosave, weather or Android workload. Dynamic motion samples disclose any timing-dependent differences. Frame intervals use monotonic frame_post_draw wall time, not fixed simulation or presentation timing. Shared-host software-render results are observations, not causal speedup or physical-device acceptance.","physical_A35":false,"subjective_listening":"pending"}
	report.run=run_tag;report.complete=true;report.wall_seconds=float(Time.get_ticks_usec()-started_usec)/1000000.0
	report.launch=launch_proof;report.launch_sha256=launch_sha
	report.memory_limits="Static engine memory includes retained harness observations. Candidate rows contain richer gait/navigation/audio dictionaries; first-to-last growth is not an isolated runtime leak or cost measurement."
	var output:=FileAccess.open(output_prefix+".json",FileAccess.WRITE)
	if output!=null:output.store_string(JSON.stringify(json_value(report),"\t"));output.close()
	else:report.passed=false;push_error("Cannot write Fauna profile report")
	var checkpoint:=FileAccess.open(output_prefix+"-progress.json",FileAccess.WRITE)
	if checkpoint!=null:
		checkpoint.store_string(JSON.stringify({"complete":true,"passed":report.passed,"report":output_prefix+".json","sha256":FileAccess.get_sha256(output_prefix+".json")},"\t"));checkpoint.close()
	print("FAUNA_PROFILE_REPORT ",output_prefix+".json")
	world.queue_free()
	for i in 6:await process_frame
	print("OROM_FAUNA_QUALITY_PROFILE_OK" if report.passed else "OROM_FAUNA_QUALITY_PROFILE_FAILED")
	quit(0 if report.passed else 1)
