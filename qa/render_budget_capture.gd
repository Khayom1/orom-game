extends SceneTree
## Actual full-scene image/cost experiment. The changed pixel count is explicit.
## Simulation is frozen after real loading; this is not ordinary-gameplay FPS.
const Scene=preload("res://game/main.tscn")
const Shore=preload("res://game/shore.gd")
const Rural=preload("res://game/rural_layout.gd")
const Climate=preload("res://game/climate.gd")
const Budget=preload("res://game/render_budget.gd")
const SIZE=Vector2i(2340,1080)
const MIN_DRAWS=24
const STABLE_DRAWS=12
const MAX_DRAWS=60
const PHOTO_WALL_MS=90000
const SETUP_RETIRE_DRAWS=4
const SOURCES=["game/main.gd","game/render_budget.gd","game/atmosphere.gd","game/climate.gd","game/rural_layout.gd","game/rural_world.gd","game/world_stream.gd","shaders/terrain.gdshader","shaders/rural_terrain.gdshader","shaders/panorama.gdshader","shaders/lake_sky.gdshaderinc","shaders/water.gdshader","qa/render_budget_capture.gd"]
var game:Node3D
var lens:Camera3D
var checks:Array[Dictionary]=[]
var blocks:Array[Dictionary]=[]
var photos:Array[Dictionary]=[]
var loadings:Array[Dictionary]=[]
var output_observations:Array[Dictionary]=[]
var source_before:Dictionary={}
var started:=0

func _initialize()->void:run.call_deferred()
func check(label:String,value:bool,detail:Variant=null)->bool:
	checks.append({"test":label,"passed":value,"detail":detail})
	print(("PASS " if value else "FAIL ")+label+" "+str(detail))
	progress(label)
	return value
func progress(label:String)->void:
	# A killed process must retain its completed observations, never a final PASS.
	# Called between checks/blocks only, outside the sixty measured intervals.
	var destination:="res://build/render-budget-progress.json"
	var temporary:=destination+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:
		push_error("Cannot preserve render-budget progress")
		return
	var serialized:=JSON.stringify({"phase":"progress_only","accepted":false,"last_check":label,"elapsed_wall_seconds":float(Time.get_ticks_msec()-started)/1000.0,"checks":checks,"completed_blocks":blocks.size(),"completed_photos":photos.size(),"output_observations":output_observations,"source_before":source_before},"\t")
	var stored:bool=file.store_string(serialized)
	file.flush()
	var write_error:Error=file.get_error()
	file.close()
	if not stored or write_error!=OK or FileAccess.get_file_as_bytes(temporary)!=serialized.to_utf8_buffer():
		push_error("Cannot write complete render-budget progress record: "+str(write_error))
		return
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(destination))!=OK:
		push_error("Cannot finalize render-budget progress record")
func hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func draw()->void:
	await process_frame
	await RenderingServer.frame_post_draw
func retire_setup_targets()->void:
	# Separate rapid setup reallocations by real rendered frames. No timed ABBA
	# samples, original warm draws, assertion or wall bound is removed.
	for i in SETUP_RETIRE_DRAWS:await draw()
func observe_output(label:String)->Dictionary:
	# In official4.6.3, ViewportTexture.get_size applies canvas stretch again
	# for Window. Read actual rendered pixels; retain that reported size too.
	var texture:ViewportTexture=root.get_texture()
	var image:Image=texture.get_image()
	var pixels:Vector2i=image.get_size() if image!=null and not image.is_empty() else Vector2i.ZERO
	var reported:Vector2=texture.get_size()
	var logical:Vector2=root.get_visible_rect().size
	var stretch:Vector2=root.get_stretch_transform().get_scale()
	var row:={"label":label,"window":[root.size.x,root.size.y],"readback":[pixels.x,pixels.y],"reported_texture":[reported.x,reported.y],"logical_ui":[logical.x,logical.y],"stretch":[stretch.x,stretch.y],"mode":root.content_scale_mode,"aspect":root.content_scale_aspect}
	output_observations.append(row)
	return row
func optical()->Dictionary:
	var environment:Environment=game.world_environment.environment
	return {"camera":str(lens.global_transform),"fov":lens.fov,"near":lens.near,"far":lens.far,"clock":game.clock_seconds,"sun":str(game.sun.global_transform),"energy":game.sun.light_energy,"fog":environment.fog_enabled,"fog_density":environment.fog_density,"fog_color":str(environment.fog_light_color),"exposure":environment.tonemap_exposure,"viewport":str(root.size),"ui_rect":str(root.get_visible_rect()),"stretch":root.content_scale_mode,"shadow_distance":game.sun.directional_shadow_max_distance}
func counters()->Dictionary:
	var rid:=root.get_viewport_rid()
	return {"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(rid),"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(rid),"scale":root.scaling_3d_scale}
static func readiness_blockers(stream:Dictionary,content:Dictionary)->int:
	var blocked:=0
	if not stream.backdrop_ready:blocked|=1
	if stream.worker_active:blocked|=2
	if stream.finalizing:blocked|=4
	if stream.queued_cells!=0:blocked|=8
	if stream.queued_unloads!=0:blocked|=16
	if content.decor_pending:blocked|=32
	if not content.sites_building.is_empty():blocked|=64
	return blocked

class ReadinessTrace:
	extends RefCounted
	const FIELDS=["backdrop_not_ready","stream_worker_active","stream_finalizing","queued_cells","queued_unloads","decor_pending","sites_building"]
	const SNAPSHOT_INTERVAL_MS=250
	const TAIL_LIMIT=8
	var observations:=0
	var blocked_frames:=PackedInt64Array()
	var transitions:=PackedInt64Array()
	var last_blocked_ms:=PackedInt64Array()
	var previous_mask:=-1
	var readiness_resets:=0
	var state_resets:=0
	var longest_observed_stability_ms:=0
	var sample_due_ms:=0
	var first_sample:Dictionary={}
	var recent_samples:Array[Dictionary]=[]

	func _init()->void:
		blocked_frames.resize(FIELDS.size())
		transitions.resize(FIELDS.size())
		last_blocked_ms.resize(FIELDS.size())
		last_blocked_ms.fill(-1)

	func observe(mask:int,elapsed_ms:int,stable_ms:int,state_changed:bool)->void:
		if mask!=0:readiness_resets+=1
		if state_changed:state_resets+=1
		longest_observed_stability_ms=maxi(longest_observed_stability_ms,stable_ms)
		for i in FIELDS.size():
			var bit:=1<<i
			if (mask&bit)!=0:
				blocked_frames[i]+=1
				last_blocked_ms[i]=elapsed_ms
			if previous_mask>=0 and ((mask^previous_mask)&bit)!=0:transitions[i]+=1
		previous_mask=mask
		observations+=1

	func sample(row:Dictionary)->void:
		sample_due_ms=int(row.wall_ms)+SNAPSHOT_INTERVAL_MS
		if first_sample.is_empty():
			first_sample=row
			return
		if recent_samples.size()==TAIL_LIMIT:recent_samples.pop_front()
		recent_samples.append(row)

	func summary(last_sample:Dictionary)->Dictionary:
		var conditions:Dictionary={}
		for i in FIELDS.size():
			conditions[FIELDS[i]]={"blocked_frames":blocked_frames[i],"transitions":transitions[i],"last_blocked_ms":last_blocked_ms[i] if last_blocked_ms[i]>=0 else null}
		return {"observations":observations,"conditions":conditions,"readiness_resets":readiness_resets,"state_resets":state_resets,"longest_observed_stability_ms":longest_observed_stability_ms,"first_sample":first_sample,"recent_samples":recent_samples,"last_sample":last_sample}

func readiness_snapshot(stream:Dictionary,content:Dictionary,wall_ms:int,stable_ms:int,mask:int)->Dictionary:
	# Inspect the real job objects, but only copy scalar progress. Never retain a
	# Node, Mesh, full placement/geometry array or pointer in diagnostics.
	var decor_job:Dictionary=game.rural_world._decor_job
	var decor_progress:Dictionary={}
	if not decor_job.is_empty():
		var cell:Vector2i=decor_job.key
		var stage:String="attach" if int(decor_job.batch)>=9 else str(decor_job.stage)
		decor_progress={"cell":[cell.x,cell.y],"stage":stage,"cursor":int(decor_job.cursor),"batch":int(decor_job.batch)}
	var pending:Dictionary={}
	for id in content.sites_building:
		var site:Node3D=game.rural_world._pending.get(id)
		if not is_instance_valid(site):continue
		var cursor:int=site._build_cursor
		var home_count:int=site.home_definitions.size()
		var stage:String="homes" if cursor<home_count else ("teahouse" if cursor==home_count else "vehicles_and_walk_points")
		if site.is_built:stage="waiting_for_promotion"
		pending[id]={"stage":stage,"cursor":cursor,"homes":home_count,"build_peak_usec":site.build_max_usec}
	return {"wall_ms":wall_ms,"blocking_mask":mask,"stable_ms":stable_ms,"resident_cells":stream.resident_cells,"queued_cells":stream.queued_cells,"queued_unloads":stream.queued_unloads,"decor_cells":content.decor_cells,"decor_created":content.decor_created,"decor_removed":content.decor_removed,"decor_cancelled":content.decor_cancelled,"decor_work_frames":content.decor_work_frames,"decor_work_ms":content.decor_work_ms,"decor_job":decor_progress,"pending_sites":pending,"sites_loaded":content.sites_loaded,"landmarks":content.landmarks}

func settle_scene(label:String)->bool:
	RenderingServer.set_render_loop_enabled(false)
	var begin:=Time.get_ticks_msec()
	var stable_since:=begin
	var previous:=""
	var stream:Dictionary={}
	var content:Dictionary={}
	var trace:=ReadinessTrace.new()
	var observed_ms:=0
	var stable_ms:=0
	var mask:=0
	while Time.get_ticks_msec()-begin<90000:
		await process_frame
		stream=game.world_stream.diagnostics()
		content=game.rural_world.diagnostics()
		var ready:bool=stream.backdrop_ready and not stream.worker_active and not stream.finalizing and stream.queued_cells==0 and stream.queued_unloads==0 and not content.decor_pending and content.sites_building.is_empty()
		var state:=str([stream.resident_cells,content.decor_cells,content.sites_loaded,content.landmarks])
		var state_changed:bool=state!=previous
		if not ready or state_changed:stable_since=Time.get_ticks_msec()
		previous=state
		if ready and Time.get_ticks_msec()-stable_since>=1500:
			loadings.append({"wall_ms":Time.get_ticks_msec()-begin,"stream":stream,"content":content})
			RenderingServer.set_render_loop_enabled(true)
			return check("real content finishes before each frozen view",true,loadings.back())
		observed_ms=Time.get_ticks_msec()-begin
		stable_ms=0 if not ready else observed_ms-(stable_since-begin)
		mask=readiness_blockers(stream,content)
		trace.observe(mask,observed_ms,stable_ms,state_changed)
		if observed_ms>=trace.sample_due_ms:
			trace.sample(readiness_snapshot(stream,content,observed_ms,stable_ms,mask))
	RenderingServer.set_render_loop_enabled(true)
	var last_sample:Dictionary={}
	if not stream.is_empty() and not content.is_empty():
		last_sample=readiness_snapshot(stream,content,observed_ms,stable_ms,mask)
	return check("real content finishes before each frozen view",false,{"scenario":label,"wall_ms":Time.get_ticks_msec()-begin,"stream":stream,"content":content,"readiness_trace":trace.summary(last_sample)})
func stable_photo(label:String)->bool:
	var begin:=Time.get_ticks_msec()
	var previous:=PackedByteArray()
	var stable:=0
	var observations:Array[Dictionary]=[]
	var image:Image
	for step in MAX_DRAWS:
		await draw()
		image=root.get_texture().get_image()
		if image==null or image.is_empty():break
		var pixels:=image.get_data()
		var same:bool=not previous.is_empty() and previous==pixels
		stable=stable+1 if same else 0
		var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(pixels)
		observations.append({"draw":step+1,"pixel_sha256":hash.finish().hex_encode(),"same":same,"stable":stable,"wall_ms":Time.get_ticks_msec()-begin})
		previous=pixels
		if step+1>=MIN_DRAWS and stable>=STABLE_DRAWS:break
		if Time.get_ticks_msec()-begin>=PHOTO_WALL_MS:break
	var valid:bool=image!=null and not image.is_empty() and image.get_size()==SIZE and image.get_format() in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8]
	var ready:bool=valid and observations.size()>=MIN_DRAWS and stable>=STABLE_DRAWS and Time.get_ticks_msec()-begin<=PHOTO_WALL_MS
	if not check(label+" reaches stable real2340x1080 pixels",ready,{"observations":observations,"format":image.get_format() if image!=null else -1}):return false
	var path:="res://build/render-budget-"+label+".png"
	if not check(label+" actual image saved",image.save_png(path)==OK):return false
	photos.append({"path":path,"sha256":FileAccess.get_sha256(path),"size":[image.get_width(),image.get_height()],"image_format":image.get_format(),"image_channels":3 if image.get_format()==Image.FORMAT_RGB8 else 4,"observations":observations,"scale":root.scaling_3d_scale,"counters":counters()})
	return true
func measure(label:String,automatic:bool)->bool:
	# Explicitly compare old0.85 ceiling against the proposed automatic budget.
	# All game process callbacks are frozen, including the adaptive feedback loop.
	var before:=optical()
	game.settings.adaptive=automatic;game._apply_settings()
	var expected:float=Budget.limits(SIZE,1,automatic).ceiling
	if not check(label+" selects disclosed ceiling",is_equal_approx(root.scaling_3d_scale,expected),game._render_budget):return false
	if not await stable_photo(label):return false
	for frame in 24:await draw()
	var raw:Array[Dictionary]=[]
	var begin:=Time.get_ticks_usec();var previous:=begin
	var first_frame:=Engine.get_frames_drawn();var previous_frame:=first_frame
	for sample in 60:
		await draw()
		var now:=Time.get_ticks_usec();var frame:=Engine.get_frames_drawn()
		var row:=counters();row.at_usec=now;row.interval_ms=float(now-previous)/1000.0
		row.frame=frame;row.frame_delta=frame-previous_frame;raw.append(row)
		previous=now;previous_frame=frame
	var unchanged:=before==optical()
	blocks.append({"label":label,"automatic":automatic,"first_frame":first_frame,"started_usec":begin,"ended_usec":previous,"raw":raw,"warm_draws":24,"optical":before,"optical_unchanged":unchanged,"budget":game._render_budget.duplicate(true),"sampled_state":{"time_scale":Engine.time_scale,"main_process_mode":game.process_mode,"main_processing":game.is_processing(),"physics_ticks_per_second":Engine.physics_ticks_per_second,"frame_cap":Engine.max_fps,"inspection":game.inspection}})
	return check(label+" preserves scene and all60 ordered measured intervals",unchanged and raw.size()==60 and raw.all(func(row):return row.frame_delta==1 and is_finite(row.interval_ms) and row.interval_ms>0 and is_equal_approx(row.scale,expected)))
func scenario(label:String,hour:float,eye:Vector3,target:Vector3)->bool:
	game.process_mode=Node.PROCESS_MODE_INHERIT;Engine.time_scale=1.0
	game.set_process(false);game.player.set_physics_process(false)
	game.player.global_position=eye-Vector3.UP*1.62
	lens.global_position=eye;lens.look_at(target);lens.make_current()
	game._update_rural_observers()
	if not await settle_scene(label):return false
	game.climate.elapsed_seconds=(hour-Climate.START_HOUR)*60.0
	game.clock_seconds=hour*60.0;game._update_climate(0.0)
	game.atmosphere.apply(Climate.sample(hour),eye,0.0,false)
	game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0.0
	for i in 4:
		if not await measure(label+"-"+str(i)+("-automatic" if i in [1,2] else "-old-ceiling"),i in [1,2]):return false
	return true
func run()->void:
	started=Time.get_ticks_msec();source_before=hashes();root.size=SIZE
	DirAccess.make_dir_recursive_absolute("res://build")
	if not check("actual Mobile Vulkan required",RenderingServer.get_current_rendering_method()=="mobile" and RenderingServer.get_current_rendering_driver_name()=="vulkan" and DisplayServer.get_name()!="headless"):await finish();return
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.set_process(false);game.frame_sampling_active=false
	game.player.enabled=false;game.player.visible=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	game.settings.quality=1;game.settings.adaptive=true;game.settings.fps=0;game._apply_settings()
	lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=850;game.add_child(lens)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await draw()
	var initial_output:=observe_output("initial")
	if not check("actual output Window and readback are2340x1080",root.size==SIZE and initial_output.readback==[SIZE.x,SIZE.y] and game._render_surface_size()==SIZE,initial_output):await finish();return
	await retire_setup_targets()
	game.adaptive_scale=.62;root.scaling_3d_scale=.62
	var volume:float=game.settings.nature_volume
	game._setting_changed(&"nature_volume",.37)
	if not check("actual main volume handler preserves settled resolution",is_equal_approx(root.scaling_3d_scale,.62)):await finish();return
	await retire_setup_targets()
	game._setting_changed(&"nature_volume",volume)
	game._setting_changed(&"quality",1)
	if not check("actual main explicit quality handler restores valid ceiling",is_equal_approx(root.scaling_3d_scale,2.0/3.0)):await finish();return
	await retire_setup_targets()
	root.size=Vector2i(1280,720)
	await draw()
	var small_output:=observe_output("resized-small")
	if not check("actual surface signal restores720p ceiling",root.size==Vector2i(1280,720) and small_output.readback==[1280,720] and is_equal_approx(root.scaling_3d_scale,.85),small_output):await finish();return
	await retire_setup_targets()
	game.adaptive_scale=.73;root.scaling_3d_scale=.73
	await retire_setup_targets()
	root.size=SIZE
	await draw()
	var restored_output:=observe_output("restored")
	if not check("actual surface signal clamps prior adaptive fraction",root.size==SIZE and restored_output.readback==[SIZE.x,SIZE.y] and is_equal_approx(root.scaling_3d_scale,.60),restored_output):await finish();return
	game._setting_changed(&"quality",1)
	if not await scenario("coast-day",8.5,Vector3(64,Shore.height(64,38)+3,38),Vector3(111,Shore.height(111,64),64)):await finish();return
	if not await scenario("village-fog",14.65,Vector3(-250,Rural.height(-250,760)+1.62,760),Vector3(-250,44,945)):await finish();return
	await finish()
func finish()->void:
	Engine.time_scale=1.0
	if is_instance_valid(game):
		var start:=Time.get_ticks_msec();var retiring:int=game.soundscape.shutdown()
		while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()-start<1000:await draw()
		check("audio retires before scene teardown",game.soundscape.playbacks_retired(),retiring)
	check("all eight ABBA blocks and originals completed",blocks.size()==8 and photos.size()==8)
	check("declared source unchanged",source_before==hashes())
	var passed:=checks.all(func(row):return row.passed)
	var screen:=DisplayServer.screen_get_size()
	var report:={"schema":"orom-render-budget-image-cost-v1","passed":passed,"checks":checks,"blocks":blocks,"photos":photos,"loading":loadings,"source_before":source_before,"source_after":hashes(),"engine":Engine.get_version_info(),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"window":[root.size.x,root.size.y],"screen":[screen.x,screen.y],"elapsed_wall_seconds":float(Time.get_ticks_msec()-started)/1000.0,"scope":"Full real main scene at2340x1080. Disclosed render-scale policy comparison in two frozen views, ABBA,24 warm/60 actual measured draws each. Actual stable output images retained. Native UI remains at the same output size. Includes renderer LOD responses if any. No ordinary AI/save/audio CPU, Android, physical A35 FPS/heat, or automatic visual acceptance claim."}
	report.output_observations=output_observations
	FileAccess.open("res://build/render-budget-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	if is_instance_valid(game):game.queue_free()
	for i in 12:await process_frame
	print("OROM_RENDER_BUDGET_RENDER_OK" if passed else "OROM_RENDER_BUDGET_RENDER_FAILED")
	quit(0 if passed else 1)
