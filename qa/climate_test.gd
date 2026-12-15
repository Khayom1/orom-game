extends SceneTree
const Climate = preload("res://game/climate.gd")
const Shore = preload("res://game/shore.gd")
const Scene = preload("res://game/main.tscn")
var checks: Array[Dictionary] = []
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, detail: Variant = "") -> void:
	failed = failed or not ok
	checks.append({"test":label, "passed":ok, "detail":detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func _run() -> void:
	var climate := Climate.new()
	var start: float = climate.conditions.hour
	climate.advance(60)
	check("exactly one game hour in 60 foreground seconds", absf(climate.conditions.hour-start-1.0)<0.000001, climate.conditions.hour)
	climate.advance(1380.0)
	check("full 24 hour clock in 1440 seconds", absf(climate.conditions.hour-start)<0.000001 and climate.conditions.day==1, climate.conditions)
	check("minute rollover", Climate.display_time(23.9999)=="23:59" and Climate.display_time(24)=="00:00")
	var max_variation := 0.0
	var last := Climate.sample(0)
	var arrivals := []
	var shelter_hours := 0
	for seconds in 5760:
		var state := Climate.sample(seconds/60.0)
		if state.rain>0.0 and last.rain==0.0:
			arrivals.append({"hour":seconds/60.0,"cloud":last.cloud,"front":last.front,"wind":last.wind})
		for key in ["rain","wind","fog","wetness","cloud","daylight"]:
			max_variation=maxf(max_variation, absf(state[key]-last[key]))
		if state.shelter: shelter_hours+=1
		last=state
	var predicted := true
	for event in arrivals:
		predicted = predicted and event.cloud > 0.85 and event.front > 0.9 and event.wind > 0.56
	check("96h time series stays continuous",max_variation < 0.095,max_variation)
	check("three rain fronts in four days preceded by cloud and wind",predicted and arrivals.size()==3,arrivals)
	var before := Climate.sample(10)
	var storm := Climate.sample(12.5)
	var after := Climate.sample(14.5)
	check("forecast and shower share the same clock",absf(before.rain_in - 1.85) < 0.001 and before.rain==0 and storm.rain>0.67 and storm.shelter)
	check("residual wetness dries over hours", after.rain==0 and after.wetness > 0.77 and Climate.sample(16.5).wetness < after.wetness and Climate.sample(18).wetness==0,after.wetness)
	check("foggy mornings, dark nights and sunny afternoons",Climate.sample(53.5).fog>0.8 and Climate.sample(23).night and Climate.sample(33.5).daylight==1.0 and shelter_hours>0)
	check("track and shoreline have distinct surfaces", Shore.surface(Vector3(0,0.4,4))==&"sand" and Shore.surface(Vector3(0,1,12.5))==&"gravel")
	var game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.set_process(false)
	game.smoke_test = true
	game.life.save_enabled = false
	await physics_frame
	await process_frame
	# Dummy rendering cannot read MultiMesh buffers. Measure the exact instance
	# placements submitted to RenderingServer and check GPU buffers in Vulkan.
	var min_grass: float = game.nature.grass_clearance
	var grass_count: int = game.nature.grass_instances
	check("grass roots excluded from active beach",grass_count>500 and min_grass>6.9,{"instances":grass_count,"nearest":min_grass})
	game._update_climate(258)
	check("live scene draws rain and notifies life",game.atmosphere.rain.visible and game.atmosphere.rain.multimesh.visible_instance_count > 0 and game.life.rain>0.7 and absf(game.life.hour - 12.5) < 0.0001)
	game._update_climate(120)
	check("rain stops while terrain still glistens",not game.atmosphere.rain.visible and game.terrain_material.get_shader_parameter("rain_wetness")>0.76)
	game._update_climate(480)
	check("night illumination dims, NPC clock stays in sync",game.sun.light_energy<0.15 and game.life.hour>22 and game.world_environment.environment.ambient_light_energy<0.16)
	# Observe real evaluated soles, rather than calling an audio event at an
	# invented position. Footprints are now grounded contact events.
	game.player.position=Vector3(0,Shore.height(0,4)+.02,4)
	game.player.yaw=-PI/2;game.player.reset_motion()
	for i in 18:await physics_frame
	var walk:=InputEventKey.new();walk.physical_keycode=KEY_W;walk.pressed=true;Input.parse_input_event(walk);Input.flush_buffered_events()
	for i in 42:await physics_frame
	walk=InputEventKey.new();walk.physical_keycode=KEY_W;walk.pressed=false;Input.parse_input_event(walk);Input.flush_buffered_events()
	var newest:Dictionary={}
	for record:Dictionary in game.beach.records:
		if not record.is_empty() and record.source=="evaluated_player_sole" and (newest.is_empty() or record.sequence>newest.sequence):newest=record
	var print_transform:Transform3D=newest.get("transform",Transform3D.IDENTITY)
	check("footstep deposits an oriented tread on sand",not newest.is_empty() and absf(print_transform.origin.y-Shore.height(print_transform.origin.x,print_transform.origin.z))<0.02,print_transform.origin)
	var initial_cursor:int=game.beach.cursor
	for i in 67: game.beach.stamp(Vector3(1,0.4,4),0,1)
	check("tracks reuse a finite batch",game.beach.cursor==(initial_cursor+67)%60 and game.beach.prints.instance_count==60)
	game.queue_free()
	await process_frame
	var output:=FileAccess.open("res://build/climate.json",FileAccess.WRITE)
	output.store_string(JSON.stringify({"passed":not failed,"checks":checks,"source":"Godot %s climate and runtime integration, simulated time inputs" % Engine.get_version_info().string},"\t"))
	output.close()
	if not failed: print("OROM_CLIMATE_OK")
	quit(1 if failed else 0)
