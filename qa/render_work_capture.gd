extends SceneTree
## Same-world source15/candidate render-work comparison after streaming settles.
## Staged cameras and frozen simulation isolate rendering, not shipping CPU/audio.
const Scene=preload("res://game/main.tscn")
const ReferenceWorld=preload("res://qa/fixtures/rural_world_5ca9795.gd")
const Climate=preload("res://game/climate.gd")
const CurrentWater=preload("res://shaders/water.gdshader")
const SOURCES:=["game/main.gd","game/orchard_lod.gd","game/rural_world.gd","game/nature.gd","game/rural_layout.gd","game/world_stream.gd","game/atmosphere.gd","game/climate.gd","game/shore.gd","game/phone.gd","game/product_world.gd","shaders/foliage.gdshader","shaders/lake_sky.gdshaderinc","shaders/lake_motion.gdshaderinc","shaders/water.gdshader","shaders/panorama.gdshader","shaders/terrain.gdshader","shaders/rural_terrain.gdshader","qa/fixtures/water_5ca9795.gdshader","qa/fixtures/lake_sky_5ca9795.gdshaderinc","qa/fixtures/rural_world_5ca9795.gd","qa/fixtures/render_work_5ca9795.json","qa/render_work_capture.gd"]
const WATER_PARAMETERS:=["field","ridges","dir_to_sun","sky_state","drift","mist","bed","rain","clock_seconds","breeze","impulse_0","impulse_1","impulse_2","impulse_3","impulse_4","impulse_5","impulse_6","impulse_7"]
const PHOTO_MIN_DRAWS:=24
const PHOTO_STABLE_DRAWS:=12
const PHOTO_MAX_DRAWS:=60
const PHOTO_MAX_WALL_MS:=90000
var game:Node3D
var lens:Camera3D
var previous_water:Shader
var previous_world:Node3D
var previous_trees:Node3D
var orchard:Node3D
var lod:Node3D
var checks:Array[Dictionary]=[]
var images:Array[String]=[]
var image_pairs:Array[Dictionary]=[]
var measurements:Array[Dictionary]=[]
var loading:Array[Dictionary]=[]
var source_before:Dictionary={}
var water_uniforms:Dictionary={}
var started:=0

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var result:Dictionary={}
	for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func frames(count:int)->void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw
func stats()->Dictionary:
	return {"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)}
func photo(label:String)->Dictionary:
	# The unchanged source15 shader changed again on draws9..13 after an
	# earlier stable plateau2..8: incremental sky radiance was still updating.
	# Observe actual pixels after the evidenced minimum, without changing the
	# production sky mode or relaxing the independent A/B <=1 pixel criterion.
	var begin:=Time.get_ticks_msec()
	var previous:=PackedByteArray()
	var stable:=0
	var observations:Array[Dictionary]=[]
	var image:Image
	for draw in PHOTO_MAX_DRAWS:
		await frames(1)
		image=root.get_texture().get_image()
		var pixels:=image.get_data()
		var identical:bool=not previous.is_empty() and pixels==previous
		stable=stable+1 if identical else 0
		var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(pixels)
		observations.append({"actual_draw":draw+1,"sha256_pixels":hash.finish().hex_encode(),"unchanged_from_previous":identical,"stable_streak":stable,"elapsed_wall_ms":Time.get_ticks_msec()-begin})
		previous=pixels
		if draw+1>=PHOTO_MIN_DRAWS and stable>=PHOTO_STABLE_DRAWS:break
		if Time.get_ticks_msec()-begin>=PHOTO_MAX_WALL_MS:break
	var elapsed_ms:=Time.get_ticks_msec()-begin
	var channels:=3 if image.get_format()==Image.FORMAT_RGB8 else (4 if image.get_format()==Image.FORMAT_RGBA8 else 0)
	var ready:bool=observations.size()>=PHOTO_MIN_DRAWS and stable>=PHOTO_STABLE_DRAWS and elapsed_ms<=PHOTO_MAX_WALL_MS and channels>0
	var settling:={"ready":ready,"actual_draws":observations.size(),"stable_consecutive_observations":stable,"minimum_draws":PHOTO_MIN_DRAWS,"required_stable_observations":PHOTO_STABLE_DRAWS,"maximum_draws":PHOTO_MAX_DRAWS,"maximum_wall_ms":PHOTO_MAX_WALL_MS,"elapsed_wall_ms":elapsed_ms,"observations":observations}
	check(label+" reaches unchanged rendered pixels before capture",ready,{"actual_draws":observations.size(),"stable_consecutive_observations":stable,"elapsed_wall_ms":settling.elapsed_wall_ms})
	var file:="res://build/render-work-"+label+".png"
	image.save_png(file);images.append(file)
	var row:=stats();row.path=file;row.sha256=FileAccess.get_sha256(file);row.settling=settling
	row.image_channels=channels;row.image_format="RGB8" if channels==3 else ("RGBA8" if channels==4 else "unsupported")
	row.image_size=[image.get_width(),image.get_height()];row.pixel_sha256=observations[-1].sha256_pixels
	return {"image":image,"row":row}
func difference(a:Image,b:Image)->Dictionary:
	var first:=a.get_data();var second:=b.get_data();var maximum:=0;var changed:=0;var total:=0.0
	for i in first.size():
		var delta:=absi(int(first[i])-int(second[i]));maximum=maxi(maximum,delta);total+=delta
		if delta>0:changed+=1
	return {"maximum_channel_delta":maximum,"mean_channel_delta":total/first.size(),"changed_channels":changed}
func water(candidate:bool)->void:
	game.water_material.shader=CurrentWater if candidate else previous_water
	for key in water_uniforms:game.water_material.set_shader_parameter(key,water_uniforms[key])
func save_water_uniforms()->void:
	water_uniforms.clear()
	for key in WATER_PARAMETERS:water_uniforms[key]=game.water_material.get_shader_parameter(key)
func trees(candidate:bool)->void:
	lod.visible=candidate;previous_trees.visible=not candidate
	lod.update_from_cameras(0,true)
func climate(hour:float)->void:
	game.climate.elapsed_seconds=(hour-Climate.START_HOUR)*60
	game.clock_seconds=hour*60;game._update_climate(0)
	game.atmosphere.apply(Climate.sample(hour),lens.global_position,0,false)
	save_water_uniforms()

func settle(at:Vector3,label:String)->bool:
	game.process_mode=Node.PROCESS_MODE_INHERIT;Engine.time_scale=1
	game.player.set_physics_process(false);game.player.global_position=at
	game.player.reset_motion();game._update_rural_observers()
	RenderingServer.set_render_loop_enabled(false)
	var begin:=Time.get_ticks_msec();var stable_since:=0
	var last_counts:=""
	while Time.get_ticks_msec()-begin<90000:
		await process_frame
		var terrain:Dictionary=game.world_stream.diagnostics()
		var content:Dictionary=game.rural_world.diagnostics()
		var done:bool=terrain.backdrop_ready and not terrain.worker_active and not terrain.finalizing and terrain.queued_cells==0 and terrain.queued_unloads==0 and not content.decor_pending and content.sites_building.is_empty()
		var counts:=str([terrain.resident_cells,content.decor_cells,content.sites_loaded,content.landmarks])
		if not done or counts!=last_counts:stable_since=Time.get_ticks_msec()
		last_counts=counts
		if done and stable_since>0 and Time.get_ticks_msec()-stable_since>=1500:
			loading.append({"stage":label,"wall_ms":Time.get_ticks_msec()-begin,"stream":terrain,"content":content})
			game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0
			RenderingServer.set_render_loop_enabled(true)
			check(label+" fully settles actual terrain/content before measurement",true,loading[-1])
			return true
	RenderingServer.set_render_loop_enabled(true)
	check(label+" fully settles actual terrain/content before measurement",false,game.world_stream.diagnostics())
	return false

func measure(label:String,kind:String)->void:
	# ABBA exposes order/cache/host variation. Warm-up precedes60 actual
	# wall-clock intervals. No --fixed-fps or MovieMaker is used.
	for pass_index in 4:
		var candidate:bool=pass_index in [1,2]
		if kind=="water":water(candidate)
		else:trees(candidate)
		await frames(18)
		var intervals:Array[float]=[];var calls:Array[float]=[];var primitives:Array[float]=[]
		var begin:=Time.get_ticks_usec();var previous:=begin
		for frame in 60:
			await frames(1)
			var now:=Time.get_ticks_usec();intervals.append((now-previous)/1000.0);previous=now
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var elapsed:=(Time.get_ticks_usec()-begin)/1000000.0
		var sorted:=intervals.duplicate();sorted.sort()
		var sorted_calls:=calls.duplicate();sorted_calls.sort()
		var sorted_primitives:=primitives.duplicate();sorted_primitives.sort()
		var row:=stats()
		row.merge({"stage":label,"kind":kind,"pass_index":pass_index,"candidate":candidate,"sample_frames":60,"elapsed_seconds":elapsed,"mean_fps":60.0/elapsed,"frame_p50_ms":sorted[30],"frame_p95_ms":sorted[57],"raw_frame_intervals_ms":intervals,"raw_draw_calls":calls,"raw_primitives":primitives,"median_draw_calls":sorted_calls[30],"median_primitives":sorted_primitives[30],"stream":game.world_stream.diagnostics(),"render_scale":root.scaling_3d_scale,"simulation_frozen":true,"inspection":true})
		if kind=="orchard":row.orchard_lod=lod.diagnostics()
		measurements.append(row);print("OROM_RENDER_WORK_SAMPLE ",JSON.stringify(row))

func run()->void:
	started=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute("res://build")
	check("actual Mobile renderer required",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name())
	if not checks[-1].passed:quit(1);return
	source_before=hashes()
	var receipt:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa/fixtures/render_work_5ca9795.json"))
	check("reference assembly is exact published source15",receipt.source_commit=="5ca979591d8760753b10b6f8de190d0eee429306" and receipt.files.all(func(row):return FileAccess.get_sha256("res://"+str(row.fixture))==str(row.sha256)))
	previous_water=Shader.new()
	previous_water.code=FileAccess.get_file_as_string("res://qa/fixtures/water_5ca9795.gdshader").replace("res://shaders/lake_sky.gdshaderinc","res://qa/fixtures/lake_sky_5ca9795.gdshaderinc")
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false;game.controls.hud_visible=false
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	game.player.visible=false;game.player.set_physics_process(false)
	lens=Camera3D.new();lens.fov=65;lens.near=.075;lens.far=640;game.add_child(lens)
	lens.position=Vector3(0,2.1,7);lens.rotation=Vector3(-.18,0,0);lens.make_current()
	if not await settle(Vector3(0,game._walk_height(0,7)+.05,7),"coast"):await finish();return
	for view in [{"id":"near-day","hour":8.5,"at":Vector3(0,2.1,7),"rotation":Vector3(-.18,0,0)},
		{"id":"blend-day","hour":8.5,"at":Vector3(10,14,8),"rotation":Vector3(-.105,0,0)},
		{"id":"longitude-seam","hour":8.5,"at":Vector3(0,1.1,-180),"rotation":Vector3(-.025,PI,0)},
		{"id":"rain","hour":12.5,"at":Vector3(0,2.1,7),"rotation":Vector3(-.18,0,0)},
		{"id":"fog","hour":53.5,"at":Vector3(0,2.1,7),"rotation":Vector3(-.18,0,0)},
		{"id":"night","hour":23.0,"at":Vector3(0,2.1,7),"rotation":Vector3(-.18,0,0)}]:
		lens.position=view.at;lens.rotation=view.rotation;climate(float(view.hour))
		water(false);var first:=await photo("water-"+str(view.id)+"-before")
		if not first.row.settling.ready:await finish();return
		water(true);var second:=await photo("water-"+str(view.id)+"-after")
		if not second.row.settling.ready:await finish();return
		var delta:=difference(first.image,second.image)
		image_pairs.append({"stage":"water-"+str(view.id),"before":first.row,"after":second.row,"difference":delta})
		check("water "+str(view.id)+" preserves actual sampled pixels",delta.maximum_channel_delta<=1,delta)
		check("water "+str(view.id)+" preserves geometry and draws",first.row.draw_calls==second.row.draw_calls and first.row.primitives==second.row.primitives)
		if view.id=="near-day":await measure("coast-day","water")
	water(true)
	lens.position=Vector3(-390,31,705);lens.rotation=Vector3(-.07,PI,0)
	if not await settle(Vector3(-390,game._walk_height(-390,705)+.05,705),"orchard"):await finish();return
	check("real orchard is resident before comparison",game.rural_world._landmark_nodes.has("orchard"))
	if not checks[-1].passed:await finish();return
	orchard=game.rural_world._landmark_nodes.orchard;lod=orchard.get_node("OrchardLOD")
	previous_world=ReferenceWorld.new();game.add_child(previous_world);previous_world.set_process(false)
	previous_world._tree_lods=game.rural_world._tree_lods;previous_world._bark=game.rural_world._bark;previous_world._leaf=game.rural_world._leaf
	previous_trees=Node3D.new();previous_trees.name="Source15OrchardColors";orchard.add_child(previous_trees)
	previous_world._tree_instances(previous_trees,lod.transforms)
	# Keep the real landmark's unchanged cheap shadows on both sides.
	for layer in 2:previous_trees.get_node("TreeShadow%d"%layer).visible=false
	previous_trees.visible=false
	for view in [{"id":"near","at":Vector3(-405,31,720),"target":Vector3(-405,31,735)},
		{"id":"profile","at":Vector3(-390,31,705),"target":Vector3(-390,30,735)},
		{"id":"edge","at":Vector3(-390,32,677),"target":Vector3(-405,31,720)}]:
		lens.global_position=view.at;lens.look_at(view.target);climate(8.5)
		trees(false);var first:=await photo("orchard-"+str(view.id)+"-before")
		if not first.row.settling.ready:await finish();return
		trees(true);var second:=await photo("orchard-"+str(view.id)+"-after")
		if not second.row.settling.ready:await finish();return
		var delta:=difference(first.image,second.image)
		var detail:Dictionary=lod.diagnostics()
		image_pairs.append({"stage":"orchard-"+str(view.id),"before":first.row,"after":second.row,"difference":delta,"lod":detail})
		check("orchard "+str(view.id)+" retains every original tree and physical trunk",detail.lod_counts[0]+detail.lod_counts[1]+detail.lod_counts[2]==30 and orchard.get_child(0).get_child_count()==30,detail)
		check("orchard "+str(view.id)+" adds at most four color submissions",second.row.draw_calls<=first.row.draw_calls+4,{"before":first.row,"after":second.row})
		if view.id=="near":check("orchard complete near canopy preserves actual sampled pixels",detail.lod_counts[0]==30 and delta.maximum_channel_delta<=1,delta)
		if view.id=="profile":
			check("orchard actual profile view submits fewer primitives",second.row.primitives<first.row.primitives,{"before":first.row,"after":second.row})
			await measure("orchard-profile","orchard")
	await finish()

func finish()->void:
	var source_unchanged:=source_before==hashes()
	check("all declared source bytes remain unchanged through A/B",source_unchanged)
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"files":images,"image_pairs":image_pairs,"measurements":measurements,"loading":loading,"source_hashes":source_before,"source_unchanged":source_unchanged,"reference_commit":"5ca979591d8760753b10b6f8de190d0eee429306","engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"resolution":[1280,720],"quality":"Balanced30 cap, adaptive disabled, scale0.85","elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"scope":"Staged full main scene, source15 reference/candidate shaders and orchard color assembly, identical content/lighting, complete local streaming before each stage, frozen simulation/inspection for rendering isolation. ABBA uses60 actual wall-clock frame intervals, no fixed-fps or MovieMaker. Autosave/ambient/vehicle audio excluded. This is not the historical live profile, a shipping CPU benchmark, or Galaxy A35/battery/thermal evidence."}
	FileAccess.open("res://build/render-work.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	Engine.time_scale=1;game.queue_free()
	for i in 10:await process_frame
	print("OROM_RENDER_WORK_OK" if passed else "OROM_RENDER_WORK_FAILED");quit(0 if passed else 1)
