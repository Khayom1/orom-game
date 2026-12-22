extends SceneTree
## Matched native images of the exact source16 star include and the candidate.
## The game scene, weather, camera and cubemap illumination remain the same.
const Scene=preload("res://game/main.tscn")
const Weather=preload("res://qa/night_weather_composition.gd")
const Shore=preload("res://game/shore.gd")
const Climate=preload("res://game/climate.gd")
const CurrentSky=preload("res://shaders/panorama.gdshader")
const CurrentWater=preload("res://shaders/water.gdshader")
const BASELINE_COMMIT="1cefb799ad4b6519b02ead0aded31d546c5cdf31"
const BASELINE_INCLUDE_SHA="1fa4396bbf7d20f185cdc663c5e8a7f09539c767d4abac2aadf3e39cff7c91c3"
const SOURCES:=["game/main.gd","game/atmosphere.gd","game/climate.gd","game/shore.gd","game/world_stream.gd","game/rural_world.gd","game/rural_layout.gd","game/village_layout.gd","game/audio_manager.gd","shaders/lake_sky.gdshaderinc","shaders/lake_motion.gdshaderinc","shaders/panorama.gdshader","shaders/water.gdshader","shaders/terrain.gdshader","shaders/rural_terrain.gdshader","assets/surfaces/cloud_field.png","assets/surfaces/distant_ridges.png","tools/cloud_field.py","tools/night_sky_quality_probe.py","qa/night_sky_quality_before.gdshaderinc","qa/night_sky_quality_capture.gd","qa/night_weather_composition.gd","qa/night_weather_composition_test.gd"]
const SKY_PARAMETERS:=["field","ridges","dir_to_sun","sky_state","drift","mist","light_probe"]
const WATER_PARAMETERS:=["field","ridges","dir_to_sun","sky_state","drift","mist","bed","rain","clock_seconds","breeze","impulse_0","impulse_1","impulse_2","impulse_3","impulse_4","impulse_5","impulse_6","impulse_7"]
const PHOTO_MIN_DRAWS:=24
const PHOTO_STABLE_DRAWS:=12
const PHOTO_MAX_DRAWS:=60
const PHOTO_MAX_WALL_MS:=90000
var game:Node3D
var lens:Camera3D
var previous_sky:Shader
var previous_water:Shader
var sky_parameters:Dictionary={}
var water_parameters:Dictionary={}
var checks:Array[Dictionary]=[]
var pairs:Array[Dictionary]=[]
var files:Array[String]=[]
var source_before:Dictionary={}
var asset_before:Dictionary={}
var loading:Dictionary={}
var started:=0
var weather_composition:Dictionary={}
var weather_contract:Dictionary={}
var last_weather:Dictionary={}

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->bool:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
	return ok
func hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func raw_assets()->Dictionary:
	return {"assets/visual/lighting.hdr":FileAccess.get_sha256("res://assets/visual/lighting.hdr")}
func frames(count:int)->void:
	for i in count:await process_frame;await RenderingServer.frame_post_draw
func stats()->Dictionary:
	return {"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),"texture_bytes":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"buffer_bytes":Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)}
func optical()->Dictionary:
	var env:Environment=game.world_environment.environment
	return {"sun_transform":str(game.sun.global_transform),"sun_energy":game.sun.light_energy,"sun_color":str(game.sun.light_color),"ambient_energy":env.ambient_light_energy,"ambient_color":str(env.ambient_light_color),"exposure":env.tonemap_exposure,"white":env.tonemap_white,"mapper":env.tonemap_mode,"fog_color":str(env.fog_light_color),"fog_density":env.fog_density,"sky_state":str(game.sky_material.get_shader_parameter("sky_state")),"drift":str(game.sky_material.get_shader_parameter("drift")),"camera_origin":[lens.global_position.x,lens.global_position.y,lens.global_position.z],"camera_basis":str(lens.global_basis),"fov":lens.fov,"near":lens.near,"far":lens.far,"clock":game.clock_seconds,"scale":root.scaling_3d_scale,"weather_haze":Weather.observe(game.sky_material,game.water_material,bool(weather_composition.get("active",false)))}
func retain_static_collision(node:Node)->int:
	var count:=0
	if node is StaticBody3D:node.disable_mode=CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE;count=1
	for child in node.get_children():count+=retain_static_collision(child)
	return count
func save_parameters()->void:
	for key:String in SKY_PARAMETERS:sky_parameters[key]=game.sky_material.get_shader_parameter(key)
	for key:String in WATER_PARAMETERS:water_parameters[key]=game.water_material.get_shader_parameter(key)
	weather_contract=Weather.observe(game.sky_material,game.water_material,bool(weather_composition.get("active",false)))
func variant(candidate:bool)->bool:
	game.sky_material.shader=CurrentSky if candidate else previous_sky
	game.water_material.shader=CurrentWater if candidate else previous_water
	for key:String in sky_parameters:game.sky_material.set_shader_parameter(key,sky_parameters[key])
	for key:String in water_parameters:game.water_material.set_shader_parameter(key,water_parameters[key])
	last_weather=Weather.restore(game.sky_material,game.water_material,weather_contract)
	if not bool(last_weather.valid):
		check("night variant restores the exact common weather input",false,last_weather)
		return false
	return true
func climate(hour:float)->void:
	game.climate.elapsed_seconds=(hour-Climate.START_HOUR)*60.0
	game.clock_seconds=hour*60.0
	game._update_climate(0.0)
	game.atmosphere.apply(Climate.sample(hour),lens.global_position,0.0,false)
	save_parameters()

func settle_scene()->bool:
	RenderingServer.set_render_loop_enabled(false)
	var begin:=Time.get_ticks_msec()
	var stable_since:=0
	var previous_counts:=""
	while Time.get_ticks_msec()-begin<90000:
		await process_frame
		var terrain:Dictionary=game.world_stream.diagnostics()
		var content:Dictionary=game.rural_world.diagnostics()
		var done:bool=terrain.backdrop_ready and not terrain.worker_active and not terrain.finalizing and terrain.queued_cells==0 and terrain.queued_unloads==0 and not content.decor_pending and content.sites_building.is_empty()
		var counts:=str([terrain.resident_cells,content.decor_cells,content.sites_loaded,content.landmarks])
		if not done or counts!=previous_counts:stable_since=Time.get_ticks_msec()
		previous_counts=counts
		if done and stable_since>0 and Time.get_ticks_msec()-stable_since>=1500:
			loading={"wall_ms":Time.get_ticks_msec()-begin,"stream":terrain,"content":content}
			RenderingServer.set_render_loop_enabled(true)
			return check("actual terrain/content finishes before the frozen comparison",true,loading)
	RenderingServer.set_render_loop_enabled(true)
	return check("actual terrain/content finishes before the frozen comparison",false,game.world_stream.diagnostics())

func photo(label:String)->Dictionary:
	# Incremental sky radiance may revisit pixels after an initial plateau.
	# Require the evidenced minimum and an actual stable tail, not a blind wait.
	var begin:=Time.get_ticks_msec()
	var previous:=PackedByteArray()
	var stable:=0
	var observations:Array[Dictionary]=[]
	var image:Image
	for draw in PHOTO_MAX_DRAWS:
		await frames(1)
		image=root.get_texture().get_image()
		if image==null or image.is_empty():break
		var pixels:=image.get_data()
		var identical:bool=not previous.is_empty() and pixels==previous
		stable=stable+1 if identical else 0
		var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(pixels)
		observations.append({"draw":draw+1,"pixel_sha256":hash.finish().hex_encode(),"unchanged":identical,"stable_streak":stable,"wall_ms":Time.get_ticks_msec()-begin})
		previous=pixels
		if draw+1>=PHOTO_MIN_DRAWS and stable>=PHOTO_STABLE_DRAWS:break
		if Time.get_ticks_msec()-begin>=PHOTO_MAX_WALL_MS:break
	var elapsed:=Time.get_ticks_msec()-begin
	var valid:bool=image!=null and not image.is_empty() and image.get_format() in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8]
	var ready:bool=valid and observations.size()>=PHOTO_MIN_DRAWS and stable>=PHOTO_STABLE_DRAWS and elapsed<=PHOTO_MAX_WALL_MS
	var settling:={"ready":ready,"actual_draws":observations.size(),"stable_consecutive":stable,"minimum_draws":PHOTO_MIN_DRAWS,"required_stable":PHOTO_STABLE_DRAWS,"maximum_draws":PHOTO_MAX_DRAWS,"maximum_wall_ms":PHOTO_MAX_WALL_MS,"elapsed_wall_ms":elapsed,"observations":observations}
	check(label+" reaches stable actual rendered pixels",ready,settling)
	if not valid:return {}
	var path:="res://build/night-sky-quality-"+label+".png"
	if not check(label+" saves the actual framebuffer",image.save_png(path)==OK):return {}
	files.append(path)
	var row:=stats();row.path=path;row.sha256=FileAccess.get_sha256(path)
	row.image_size=[image.get_width(),image.get_height()];row.settling=settling
	return {"image":image,"row":row}

func difference(first:Image,second:Image)->Dictionary:
	var a:=first.get_data();var b:=second.get_data()
	if first.get_size()!=second.get_size() or first.get_format()!=second.get_format():return {"valid":false}
	var maximum:=0;var changed:=0;var total:=0.0
	for i in a.size():
		var delta:=absi(int(a[i])-int(b[i]));maximum=maxi(maximum,delta);total+=delta
		if delta>0:changed+=1
	return {"valid":true,"maximum_channel_delta":maximum,"mean_channel_delta":total/a.size(),"changed_channels":changed}
func water_difference(first:Image,second:Image)->Dictionary:
	var world:=game.get_world_3d().direct_space_state
	var samples:=0;var maximum:=0.0
	for y in range(360,712,16):
		for x in range(8,1272,16):
			var pixel:=Vector2(x,y)
			var eye:=lens.project_ray_origin(pixel)
			var direction:=lens.project_ray_normal(pixel)
			if direction.y>=-0.001:continue
			var distance:float=-eye.y/direction.y
			if distance<=0.0 or distance>=lens.far:continue
			var at:Vector3=eye+direction*distance
			if absf(at.x)>275 or at.z>4.5 or at.z< -275 or Shore.height(at.x,at.z)>-0.05:continue
			var hit:=world.intersect_ray(PhysicsRayQueryParameters3D.create(eye,at-direction*0.03,1))
			if not hit.is_empty():continue
			var a:=first.get_pixel(x,y);var b:=second.get_pixel(x,y)
			maximum=maxf(maximum,maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))*255.0);samples+=1
	return {"unobstructed_lake_samples":samples,"maximum_channel_delta":maximum,"scope":"Actual camera rays to the existing lake plane; terrain/solid obstructions excluded."}

func capture_pair(label:String,hour:float,eye:Vector3,target:Vector3)->bool:
	lens.global_position=eye;lens.look_at(target);lens.make_current();climate(hour)
	var state:=optical()
	if not variant(false):return false
	var before_weather:=last_weather.duplicate(true)
	var before:=await photo(label+"-before")
	if before.is_empty() or not before.row.settling.ready:return false
	if not variant(true):return false
	var after_weather:=last_weather.duplicate(true)
	var after:=await photo(label+"-after")
	if after.is_empty() or not after.row.settling.ready:return false
	var delta:=difference(before.image,after.image)
	check(label+" keeps identical validated weather on both sky/water variants",before_weather==after_weather and bool(before_weather.valid),{"before":before_weather,"after":after_weather})
	check(label+" retains identical camera climate lights and exposure",state==optical(),state)
	check(label+" retains geometry draw calls and texture/buffer allocations",before.row.draw_calls==after.row.draw_calls and before.row.primitives==after.row.primitives and before.row.texture_bytes==after.row.texture_bytes and before.row.buffer_bytes==after.row.buffer_bytes,{"before":before.row,"after":after.row})
	if label=="day":check("daylight render remains unchanged",bool(delta.valid) and delta.maximum_channel_delta<=1,delta)
	elif label in ["coast-night","moon-night"]:check(label+" has an actual visible star-field change",bool(delta.valid) and delta.changed_channels>0,delta)
	var row:={"stage":label,"hour":hour,"before":before.row,"after":after.row,"optical":state,"difference":delta,"weather_composition":{"before":before_weather,"after":after_weather}}
	if label=="water-night":
		var water:=water_difference(before.image,after.image);row.water=water
		check("night lake reflection remains unchanged at actual clear water rays",water.unobstructed_lake_samples>100 and water.maximum_channel_delta<=1.01,water)
	pairs.append(row)
	return true

func run()->void:
	started=Time.get_ticks_msec();root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute("res://build")
	if not check("actual Mobile rendering required",RenderingServer.get_current_rendering_method()=="mobile" and DisplayServer.get_name()!="headless",RenderingServer.get_video_adapter_name()):quit(2);return
	source_before=hashes();asset_before=raw_assets()
	if not check("before include is the exact source16 file",source_before["qa/night_sky_quality_before.gdshaderinc"]==BASELINE_INCLUDE_SHA):quit(2);return
	if not check("all declared shader/game/asset bytes are present",source_before.values().all(func(value):return str(value).length()==64) and asset_before.values().all(func(value):return str(value).length()==64)):quit(2);return
	weather_composition=Weather.compose(FileAccess.get_file_as_string("res://qa/night_sky_quality_before.gdshaderinc"),FileAccess.get_file_as_string("res://shaders/lake_sky.gdshaderinc"),BASELINE_INCLUDE_SHA)
	if not check("reference preserves raw original bytes and only composes exact authorized weather",bool(weather_composition.valid),Weather.metadata(weather_composition)):quit(2);return
	previous_sky=Weather.reference_shader(FileAccess.get_file_as_string("res://shaders/panorama.gdshader"),weather_composition)
	previous_water=Weather.reference_shader(FileAccess.get_file_as_string("res://shaders/water.gdshader"),weather_composition)
	if not check("both original shader callers contain exactly one validated in-memory reference",previous_sky!=null and previous_water!=null):quit(2);return
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	game.frame_sampling_active=false;game.controls.hud_visible=false;game.set_process(false)
	game.player.enabled=false;game.player.visible=false;game.player.set_physics_process(false)
	game.rural_life.delivery.enabled=false
	lens=Camera3D.new();lens.fov=54;lens.near=.075;lens.far=640;game.add_child(lens)
	var coast_eye:=Vector3(64,Shore.height(64,38)+3,38)
	var coast_target:=Vector3(111,Shore.height(111,64),64)
	lens.global_position=coast_eye;lens.look_at(coast_target);lens.make_current()
	# Main processing is stopped for the fixed comparison before its first
	# ordinary tick; register its real player/vehicle observer union explicitly.
	game._update_rural_observers()
	if not await settle_scene():await finish();return
	var static_bodies:=retain_static_collision(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0.0
	check("frozen scene retains real static collision for the lake witness",static_bodies>100,static_bodies)
	if not await capture_pair("coast-night",22.6,coast_eye,coast_target):await finish();return
	var moon:Vector3=-Climate.sample(22.6).sun
	if not await capture_pair("moon-night",22.6,coast_eye,coast_eye+moon*100.0):await finish();return
	if not await capture_pair("cloud-night",44.1,coast_eye,coast_target):await finish();return
	if not await capture_pair("day",8.5,coast_eye,coast_target):await finish();return
	if not await capture_pair("water-night",22.6,Vector3(0,2.1,7),Vector3(0,-.5,-30)):await finish();return
	await finish()

func finish()->void:
	Engine.time_scale=1.0
	if is_instance_valid(game):
		var audio:Node=game.soundscape
		var retire_begin:=Time.get_ticks_msec();var retiring:int=audio.shutdown()
		while not audio.playbacks_retired() and Time.get_ticks_msec()-retire_begin<1000:await frames(1)
		check("native audio playbacks retire before scene shutdown",audio.playbacks_retired(),{"playbacks":retiring,"elapsed_ms":Time.get_ticks_msec()-retire_begin})
	var source_unchanged:=source_before==hashes() and asset_before==raw_assets()
	check("all declared source/asset bytes are unchanged during comparison",source_unchanged)
	check("all five actual matched scenarios completed",pairs.size()==5,pairs.size())
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"files":files,"image_pairs":pairs,"loading":loading,"source_hashes":source_before,"asset_hashes":asset_before,"source_unchanged":source_unchanged,"reference_commit":BASELINE_COMMIT,"weather_composition":Weather.metadata(weather_composition),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"resolution":[1280,720],"quality":"Balanced30 cap,0.85 render scale,adaptive disabled","elapsed_wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"visual_review":"pending independent inspection of actual PNGs","scope":"Actual full main scene, identical staged camera/climate/material parameters. Only the source16 or candidate shared star implementation differs; when the exact separately reviewed weather patch is present, both immutable reference/candidate shaders receive that identical in-memory treatment. Original source16 reference bytes remain unchanged, and independent weather optical/clear-image gates remain required. Simulation is frozen after real terrain/content loading; autosave and soundscape are disabled by inspection mode. Stable-image/resource guards are not artistic acceptance, historical APK reproduction, astronomical accuracy, a shipping CPU benchmark or physical Galaxy A35 performance evidence."}
	FileAccess.open("res://build/night-sky-quality-render.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	if is_instance_valid(game):game.queue_free()
	for i in 12:await process_frame
	previous_sky=null;previous_water=null
	print("OROM_NIGHT_SKY_QUALITY_RENDER_OK" if passed else "OROM_NIGHT_SKY_QUALITY_RENDER_FAILED")
	quit(0 if passed else 1)
