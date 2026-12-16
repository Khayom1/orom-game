extends SceneTree
## Single real #38 parking admission, on unmodified or timestamp-only copy.
## The observer is deliberately nearer the target than the activation radius
## of any other bay. Same vantage, normal Main admission, no car fixture spawn.
const Main=preload("res://game/main.tscn")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Rural=preload("res://game/rural_layout.gd")
const TARGET:="pool_sarband_02"
const NEIGHBOR:="pool_sarband_01"
var game:Node3D
var park:Node3D
var _started:=0
var _seen:Array[Dictionary]=[]
var _frames:Array[int]=[]
var _last:=0
var _memory_peak:=0
var _problems:Array[String]=[]

func _initialize()->void:
	_started=Time.get_ticks_usec()
	_run.call_deferred()

func _frame()->void:
	var t:=Time.get_ticks_usec()
	if _last>0:_frames.append(t-_last)
	_last=t
	_memory_peak=maxi(_memory_peak,int(Performance.get_monitor(Performance.MEMORY_STATIC)))

func _vehicle(car:RigidBody3D)->void:
	var cost:int=park._build_peak_usec
	park._build_peak_usec=0
	_seen.append({"id":str(car.get_meta("vehicle_id","")),"kind":str(car.get_meta("vehicle_kind","")),
		"attach_peak_usec":cost,"arrived_at_usec":Time.get_ticks_usec(),
		"parking":car.get_meta("lr070_attach_stages",{}),"ready":car.get_meta("lr070_ready_stages",{}),
		"art":car.get_meta("lr070_art_stages",{})})

func _observer()->Vector2:
	var a:=Vector2(INF,INF)
	var b:=a
	for bay in Catalog.BAYS:
		if bay.id==TARGET:a=bay.at
		if bay.id==NEIGHBOR:b=bay.at
	if not a.is_finite() or not b.is_finite():return Vector2(INF,INF)
	var origin:=a+(a-b).normalized()*59.0
	if Rural.water_height(origin.x,origin.y)>Rural.walk_height(origin.x,origin.y)-.06:return Vector2(INF,INF)
	for row in Catalog.BAYS:
		if row.id!=TARGET and row.at.distance_to(origin)<70.0:return Vector2(INF,INF)
	return origin

func _percentile(q:float)->int:
	if _frames.is_empty():return -1
	var sorted:=_frames.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(q*sorted.size())-1,0,sorted.size()-1)]

func _good_stages(data:Dictionary,fields:Array)->bool:
	if data.get("total_usec",0)<=0:return false
	var sum:=0
	for key:String in fields:
		var part:Variant=data.get(key)
		if not part is int or part<0:return false
		sum+=part
	return sum==int(data.total_usec)

func _run()->void:
	var origin:=_observer()
	if not origin.is_finite():
		push_error("No isolated dry observer for exact cold bay")
		quit(2)
		return
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	var startup:=Time.get_ticks_usec()-_started
	park=game.products.parking
	Engine.max_fps=0
	game.frame_sampling_active=false
	process_frame.connect(_frame)
	park.attached.connect(_vehicle)
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.position=Vector3(origin.x,Rural.walk_height(origin.x,origin.y)+.1,origin.y)
	game.player.reset_motion()
	var from:=Time.get_ticks_usec()
	game._update_rural_observers()
	while _seen.is_empty() and Time.get_ticks_usec()-from<6500000:
		await process_frame
	var end:=Time.get_ticks_usec()
	var strict:bool="--expect-probe" in OS.get_cmdline_user_args()
	var receipt:Dictionary={} if _seen.is_empty() else _seen[0]
	if _seen.size()!=1 or receipt.get("id","")!=TARGET or receipt.get("kind","")!="minibus":
		_problems.append("not a single real first minibus body")
	elif strict:
		var parking:Dictionary=receipt.parking
		var ready:Dictionary=receipt.ready
		var art:Dictionary=receipt.art
		if not parking.get("class_not_in_local_factory_cache",false):
			_problems.append("target Script had already passed through this parking factory")
		if not _good_stages(parking,["entry_usec","class_load_usec","instance_new_usec","configure_usec",
				"add_child_ready_usec","checkpoint_attach_usec","finalize_usec"]):
			_problems.append("parking stages missing or inconsistent")
		if not _good_stages(ready,["rigid_body_colliders_usec","art_and_attachments_usec",
				"audio_lookup_nodes_usec","shadows_controls_usec"]):
			_problems.append("body-ready stages missing or inconsistent")
		if not _good_stages(art,["author_mesh_sections_usec","door_branches_and_pivots_usec","lights_and_gauges_usec"]):
			_problems.append("art stages missing or inconsistent")
		if ready.get("total_usec",0)>parking.get("add_child_ready_usec",0) \
				or art.get("total_usec",0)>ready.get("art_and_attachments_usec",0):
			_problems.append("nested timings inconsistent")
	else:
		if not receipt.parking.is_empty() or not receipt.ready.is_empty() or not receipt.art.is_empty():
			_problems.append("plain source unexpectedly instrumented")
	var legacy_count:int=game.products.fleet.size()
	var parked:Dictionary=park.diagnostics()
	if legacy_count!=4 or parked.available_bays!=17 or parked.resident_peak!=1:
		_problems.append("unexpected fleet state in isolated bay approach")
	print("OROM_LR070_FIRST_MINIBUS_PROFILE ",JSON.stringify({"problems":_problems,"engine":Engine.get_version_info().string,
		"instrumented":strict,"target":TARGET,"observer":str(origin),"startup_usec":startup,
		"waiting_for_real_cold_park_usec":end-from,"total_until_target_usec":end-_started,
		"frame_median_usec":_percentile(.50),"frame_p95_usec":_percentile(.95),"frame_samples":_frames.size(),
		"frame_peak_usec":_percentile(1),"engine_peak_static_bytes":_memory_peak,
		"stock_slots":legacy_count,"parked":parked,"receipt":receipt,
		"scope":"headless stage wall timings; not stage CPU/I/O attribution, overall speed or device evidence"}))
	game.soundscape.shutdown()
	var until:=Time.get_ticks_msec()+1700
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<until:await process_frame
	game.queue_free()
	await process_frame
	quit(0 if _problems.is_empty() else 1)
