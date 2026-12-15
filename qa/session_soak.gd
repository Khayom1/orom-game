extends SceneTree
## Read-only observation of one complete, real-time offline day. No actor,
## weather, input, time-scale, quality, persistence or collision staging.
const Scene=preload("res://game/main.tscn")
const Steering=preload("res://game/npc_obstacle_steering.gd")
const DURATION_SECONDS:=1440.0
var game:Node3D
var output:=""
var source_commit:=""
var observations:FileAccess
var failures:Dictionary={}
var checks:Array[Dictionary]=[]
var initial:Dictionary={}
var latest:Dictionary={}
var previous_positions:Dictionary={}
var sampled_travel:Dictionary={}
var seen_activities:Dictionary={}
var extrema:Dictionary={}
var started_usec:=0
var initial_clock:=0.0
var initial_physics:=0
var orphan_baseline:=0
var samples_written:=0
var invariant_observations:=0

func _initialize()->void:run.call_deferred()

func safe(value:Variant)->Variant:
	if value is float and not is_finite(value):return "INF" if value>0 else ("-INF" if value<0 else "NaN")
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Vector2 or value is Vector2i:return [value.x,value.y]
	if value is StringName:return str(value)
	if value is Array:
		var rows:Array=[]
		for row in value:rows.append(safe(row))
		return rows
	if value is Dictionary:
		var result:Dictionary={}
		for key in value:result[str(key)]=safe(value[key])
		return result
	return value

func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":safe(detail)})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func require(label:String,passed:bool,detail:Variant="")->void:
	if not passed and not failures.has(label):
		failures[label]={"elapsed_seconds":elapsed(),"detail":safe(detail)}
		print("OROM_SOAK_INVARIANT_FAILED ",JSON.stringify({"test":label,"evidence":failures[label]}))

func elapsed()->float:return float(Time.get_ticks_usec()-started_usec)/1000000.0

func observe_invariants()->void:
	invariant_observations+=1
	var lan:Node=game.products.lan
	require("normal shipping mode remains active",not game.inspection and not game.smoke_test and not game.android_test and game.initialized)
	require("foreground and unaccelerated Balanced30 remain unchanged",not paused and game.frame_sampling_active and Engine.time_scale==1.0 and Engine.max_fps==30 and int(game.settings.quality)==1 and int(game.settings.fps)==0 and bool(game.settings.adaptive))
	require("no unrequested LAN or call",lan.state=="offline" and lan._enet==null and lan.peers.is_empty() and lan.call_state=="idle",{"state":lan.state,"call":lan.call_state})
	# Godot4.6 exposes set_input_device_active(), but no matching active-state
	# getter. Inspect the actual production permission/player/capture ownership;
	# do not invent a global native-driver observation from that setter.
	require("no unrequested microphone intent player or capture",not lan.microphone_enabled and not lan._microphone_requested and not lan._microphone_permission_pending and lan._mic_player==null and lan._capture==null)
	require("normal offline persistence remains enabled",game.world_save.enabled and not game.world_save._remote and game.world_save.last_error.is_empty(),game.world_save.diagnostics())
	var planning:Dictionary=Steering.global_diagnostics()
	require("published planner concurrency and query limits hold",planning.active_jobs<=planning.active_limit and planning.peak_active_jobs<=planning.active_limit and planning.peak_reserved_queries_per_tick<=planning.query_limit,planning)
	require("actual player position remains finite",game.player.global_position.is_finite())

func people(actors:Array,household:bool)->Array:
	var rows:Array=[]
	for actor in actors:
		var id:=str(actor.actor_id)
		var at:Vector3=actor.global_position
		if previous_positions.has(id):sampled_travel[id]=float(sampled_travel.get(id,0.0))+at.distance_to(previous_positions[id])
		previous_positions[id]=at
		var activity:=str(actor.daily_activity) if household else str(actor.state)
		if not seen_activities.has(id):seen_activities[id]={}
		seen_activities[id][activity]=true
		var row:={"id":id,"position":at,"velocity":actor.velocity,"state":actor.state,"activity":activity,"route_points":actor.route.size(),"destination":actor.destination,"seated":actor.seated,"swimming":actor.swimming,"fatigue":actor.fatigue,"steering":actor.obstacle_steering.diagnostics()}
		if household:row.merge({"goal":actor.goal_id,"arrived":actor.arrived,"completed_visits":actor.completed_visits,"reservation":actor.reservation_id})
		rows.append(row)
	return rows

func rural_people()->Array:
	# rural_life.diagnostics() calls _sync_near(); this observer deliberately
	# reads records directly so sampling cannot advance/alter the simulation.
	var rows:Array=[]
	for value:Dictionary in game.rural_life.records.values():
		rows.append({"id":value.id,"site":value.site,"mode":value.mode,"position":value.position,"activity":value.activity,"goal":value.goal,"arrived":value.arrived,"seated":value.seated,"route_points":value.route.size(),"hunger":value.hunger,"fatigue":value.fatigue,"visits":value.visits,"work_seconds":value.work_seconds})
	return rows

func save_observation()->Dictionary:
	var path:String=game.world_save.path
	var value:Dictionary=game.WorldSave.read_file(path)
	var present:=FileAccess.file_exists(path)
	var file:=FileAccess.open(path,FileAccess.READ) if present else null
	var bytes:int=file.get_length() if file!=null else 0
	if file!=null:file.close()
	return {"saves":game.world_save.saves,"restores":game.world_save.restores,"error":game.world_save.last_error,"exists":present,"checksum_valid":not value.is_empty(),"bytes":bytes,"sha256":FileAccess.get_sha256(path) if present else "","saved_clock_seconds":value.get("time",-1.0),"path":ProjectSettings.globalize_path(path)}

func track_extreme(key:String,value:float)->void:
	if not extrema.has(key):extrema[key]={"first":value,"min":value,"max":value,"last":value}
	else:
		extrema[key].min=minf(extrema[key].min,value);extrema[key].max=maxf(extrema[key].max,value);extrema[key].last=value

func snapshot(minute:int)->Dictionary:
	var stream:Dictionary=game.world_stream.diagnostics()
	var content:Dictionary=game.rural_world.diagnostics()
	require("published terrain and decor capacities hold",stream.resident_cells<=stream.max_cells and stream.physics_cells<=stream.max_physics_cells and content.decor_cells<=content.decor_limit,{"stream":stream,"content":content})
	require("persistent population identities remain present",game.life.humans.size()==6 and game.village.humans.size()==6 and game.rural_life.records.size()==12 and game.rural_fauna.records.size()==4)
	var metrics:={"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),"static_peak_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),"physics_active_objects":int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),"physics_collision_pairs":int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),"physics_islands":int(Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)),"headless_process_fps":Engine.get_frames_per_second()}
	for key in ["static_bytes","nodes","resources","objects","orphans"]:track_extreme(key,float(metrics[key]))
	track_extreme("rain",float(game.climate.conditions.rain));track_extreme("daylight",float(game.climate.conditions.daylight))
	var saved:=save_observation()
	if int(saved.saves)>0:require("normal autosave exists and passes its real checksum",saved.exists and saved.checksum_valid,saved)
	var modes:={"inspection":game.inspection,"smoke_test":game.smoke_test,"android_test":game.android_test,"time_scale":Engine.time_scale,"max_fps":Engine.max_fps,"frame_sampling_active":game.frame_sampling_active,"soundscape_enabled":game.soundscape.enabled,"guest_saving_enabled":game.life.save_enabled,"household_saving_enabled":game.village.save_enabled,"world_saving_enabled":game.world_save.enabled}
	var row:={"minute":minute,"elapsed_seconds":elapsed(),"clock_delta_seconds":game.climate.elapsed_seconds-initial_clock,"climate":game.climate.conditions.duplicate(true),"process_frames":Engine.get_process_frames(),"physics_frames":Engine.get_physics_frames(),"metrics":metrics,"runtime_mode":modes,"settings":game.settings.duplicate(true),"render_scale":root.scaling_3d_scale,"player_position":game.player.global_position,"stream":stream,"content":content,"planner":Steering.global_diagnostics(),"guests":people(game.life.humans,false),"households":people(game.village.humans,true),"rural_people":rural_people(),"rural_logical_steps":game.rural_life._logical_steps,"rural_near_sites":game.rural_life.near_sites.keys(),"delivery":game.rural_life.delivery.diagnostics(),"fauna_records":game.rural_fauna.records.size(),"fauna_bodies":game.rural_fauna.bodies.size(),"persistence":saved,"lan_state":game.products.lan.state,"lan_metrics":game.products.lan.metrics.duplicate(),"microphone_enabled":game.products.lan.microphone_enabled,"invariant_failures":failures.size()}
	var clean:Dictionary=safe(row)
	observations.store_line(JSON.stringify(clean));observations.flush();samples_written+=1
	print("OROM_SOAK_PROGRESS ",JSON.stringify({"minute":minute,"elapsed_seconds":row.elapsed_seconds,"clock_delta_seconds":row.clock_delta_seconds,"day":game.climate.conditions.day,"hour":game.climate.conditions.hour,"rain":game.climate.conditions.rain,"static_bytes":metrics.static_bytes,"nodes":metrics.nodes,"resources":metrics.resources,"saves":saved.saves,"checksum_valid":saved.checksum_valid,"invariant_failures":failures.size()}))
	return clean

func run()->void:
	output=OS.get_environment("OROM_SOAK_DIR");source_commit=OS.get_environment("OROM_SOAK_SOURCE")
	if output.is_empty() or source_commit.length()!=40 or DisplayServer.get_name()!="headless":
		push_error("Use tools/run_session_soak.py with an exact source and isolated normal headless runtime");quit(2);return
	DirAccess.make_dir_recursive_absolute(output)
	observations=FileAccess.open(output.path_join("observations.jsonl"),FileAccess.WRITE)
	if observations==null:push_error("Cannot create durable soak observations");quit(2);return
	orphan_baseline=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	game=Scene.instantiate();root.add_child(game)
	await process_frame
	started_usec=Time.get_ticks_usec();initial_clock=game.climate.elapsed_seconds;initial_physics=Engine.get_physics_frames()
	observe_invariants();initial=snapshot(0);latest=initial
	var next_check:=1.0;var next_minute:=1
	while elapsed()<DURATION_SECONDS and failures.is_empty():
		await process_frame
		if elapsed()>=next_check:observe_invariants();next_check=elapsed()+1.0
		if elapsed()>=float(next_minute)*60.0 and next_minute<24:
			latest=snapshot(next_minute);next_minute+=1
	observe_invariants();latest=snapshot(24 if elapsed()>=DURATION_SECONDS else next_minute)
	var completed:=elapsed()>=DURATION_SECONDS
	check("all 1440 real foreground seconds completed",completed,elapsed())
	check("one complete active day follows actual monotonic time",completed and absf(float(latest.clock_delta_seconds)-float(latest.elapsed_seconds))<.5 and int(latest.climate.day)-int(initial.climate.day)==1,{"real_seconds":latest.elapsed_seconds,"clock_seconds":latest.clock_delta_seconds,"start_day":initial.climate.day,"end_day":latest.climate.day})
	check("normal privacy persistence scheduling and capacity invariants held",failures.is_empty(),failures)
	check("normal physics and bounded distant life advanced",Engine.get_physics_frames()>initial_physics and int(latest.rural_logical_steps)>int(initial.rural_logical_steps),{"physics_delta":Engine.get_physics_frames()-initial_physics,"rural_logical_delta":int(latest.rural_logical_steps)-int(initial.rural_logical_steps)})
	check("normal autosave persisted the observed session without forced save",int(latest.persistence.saves)>0 and bool(latest.persistence.checksum_valid),latest.persistence)
	check("normal day night and rain phases were observed",float(extrema.daylight.min)<.3 and float(extrema.daylight.max)>.8 and float(extrema.rain.max)>.08,{"daylight":extrema.daylight,"rain":extrema.rain})
	check("both resident groups continued physical routine movement",initial.guests.any(func(row):return float(sampled_travel.get(row.id,0.0))>1.0) and initial.households.any(func(row):return float(sampled_travel.get(row.id,0.0))>1.0),sampled_travel)
	check("all minute observations were durably flushed",completed and samples_written==25,samples_written)
	# Cleanup occurs only after the observed day. Count actual asynchronous
	# playback retirement, then release the real tree and bounded worker jobs.
	var retiring:int=game.soundscape.shutdown();var retire_start:=Time.get_ticks_msec()
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()-retire_start<2000:await process_frame
	check("real ambient playbacks retire before closing the engine",game.soundscape.playbacks_retired(),{"playbacks":retiring,"elapsed_ms":Time.get_ticks_msec()-retire_start})
	game.queue_free();game=null
	for frame in 12:await process_frame
	check("scene teardown releases orphan nodes and planner jobs",int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))==orphan_baseline and int(Steering.global_diagnostics().active_jobs)==0,{"orphans_before":orphan_baseline,"orphans_after":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),"planner":Steering.global_diagnostics()})
	observations.close();observations=null
	var passed:=checks.all(func(row):return row.passed)
	var report:={"schema_version":1,"source_commit":source_commit,"passed":passed,"completed":completed,"duration_required_seconds":DURATION_SECONDS,"checks":checks,"invariant_observations":invariant_observations,"failures":failures,"samples_written":samples_written,"first":initial,"last":latest,"metric_extrema":extrema,"sampled_travel_lower_bound_m":sampled_travel,"observed_activities":seen_activities,"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"audio_driver":AudioServer.get_driver_name(),"scope":"Normal shipping-mode main scene, default Balanced30 and actual 1440 foreground seconds. No input or actor/weather/time/quality/save staging. This is an idle headless lifetime/functional observation; it does not establish rendered/A35 FPS, thermal or battery behavior, listening quality, traversed-world lifetime, or native microphone quality. Only first/last snapshots and bounded aggregates are retained by the in-engine observer; all 25 full snapshots are streamed to JSONL."}
	FileAccess.open(output.path_join("session-soak.json"),FileAccess.WRITE).store_string(JSON.stringify(safe(report),"\t")+"\n")
	print("OROM_SESSION_SOAK_OK" if passed else "OROM_SESSION_SOAK_FAILED")
	quit(0 if passed else 1)
