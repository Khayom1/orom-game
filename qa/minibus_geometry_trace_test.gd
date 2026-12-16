extends SceneTree
## Copy byte-for-byte to exact #38 for the reference run.
const Main=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const ROUTE:=["pool_sarband_02","pool_chashma_03","pool_sarband_02"]
var game:Node3D
var park:Node3D
var frame_times:Array[int]=[]
var attached:Dictionary={}
var notes:Array[Dictionary]=[]
var _started:=0
var _last_frame:=0
var memory_peak:=0

func _initialize()->void:
	_started=Time.get_ticks_usec()
	_run.call_deferred()

func _frame()->void:
	var t:=Time.get_ticks_usec()
	if _last_frame!=0:frame_times.append(t-_last_frame)
	_last_frame=t
	memory_peak=maxi(memory_peak,int(Performance.get_monitor(Performance.MEMORY_STATIC)))

func _on_attach(car:RigidBody3D)->void:
	var id:=str(car.get_meta("vehicle_id",""))
	var elapsed:int=park._build_peak_usec
	park._build_peak_usec=0 # Shared telemetry; does not change admission.
	if id not in ROUTE:return
	attached[id]={"build_usec":elapsed,"warm_used":bool(car.get_meta("orom_rohbalad_white_used",false)),
		"stages":park.diagnostics().get("white_minibus_last_attach",{})}

func _key(on:bool)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=KEY_W
	ev.pressed=on
	Input.parse_input_event(ev);Input.flush_buffered_events()

func _visit_start(at:Vector2)->Vector2:
	# Deterministic dry, modest-grade approach selection. Same code on both
	# commits; the ensuing measured walk uses actual stock input and physics.
	for direction:Vector2 in [Vector2(0,-1),Vector2(1,0),Vector2(-1,0),Vector2(0,1)]:
		var dry:=true
		var last:=INF
		for distance in range(62,88,2):
			var p:Vector2=at+direction*distance
			var h:=Layout.walk_height(p.x,p.y)
			if Layout.water_height(p.x,p.y)>h-.1 or (last!=INF and absf(h-last)>.55):
				dry=false;break
			last=h
		if dry:return at+direction*84
	return Vector2(INF,INF)

func _old_bay(id:String)->Vector2:
	for b in Catalog.BAYS:
		if b.id==id:return b.at
	return Vector2(INF,INF)

func _visit(id:String)->bool:
	var target:=_old_bay(id)
	var start:=_visit_start(target)
	if not start.is_finite():return false
	attached.erase(id)
	if id in park.diagnostics().resident:return false
	var t:=Time.get_ticks_usec()
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.position=Vector3(start.x,Layout.walk_height(start.x,start.y)+.08,start.y)
	game.player.reset_motion()
	game._update_rural_observers()
	for _k in 12:await physics_frame
	game.player.enabled=true
	game.player.set_physics_process(true)
	game.player.first_person=true
	_key(true)
	var walked:=false
	for _k in 340:
		var p:Vector3=game.player.global_position
		var v:=target-Vector2(p.x,p.z)
		if v.length()<=62.5:
			walked=true;break
		game.player.yaw=atan2(-v.x,-v.y)
		await physics_frame
	_key(false)
	var until:=Time.get_ticks_msec()+4500
	while not attached.has(id) and Time.get_ticks_msec()<until:
		await process_frame
	var case:=attached.get(id,{}) as Dictionary
	notes.append({"id":id,"walked":walked,"ready":not case.is_empty(),"route_usec":Time.get_ticks_usec()-t,
		"start":str(start),"attach":case})
	return walked and not case.is_empty()

func _quantile(k:float)->int:
	if frame_times.is_empty():return -1
	var copy:=frame_times.duplicate()
	copy.sort()
	return copy[clampi(ceili(k*copy.size())-1,0,copy.size()-1)]

func _run()->void:
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	var startup:=Time.get_ticks_usec()-_started
	Engine.max_fps=0
	game.frame_sampling_active=false
	park=game.products.parking
	park.attached.connect(_on_attach)
	process_frame.connect(_frame)
	var strict:=("--require-prepared" in OS.get_cmdline_user_args())
	var passed:=true
	for id in ROUTE:
		if not await _visit(id):passed=false;break
		if strict and not attached[id].warm_used:passed=false;break
		for _k in 20:await physics_frame
	var elapsed:=Time.get_ticks_usec()-_started
	print("OROM_MINIBUS_GEOMETRY_TRACE ",JSON.stringify({"pass":passed,"startup_usec":startup,
		"startup_and_route_usec":elapsed,"frames":frame_times.size(),"median_usec":_quantile(.5),
		"p95_usec":_quantile(.95),"peak_usec":_quantile(1),"engine_peak_static_bytes":memory_peak,
		"visits":notes,"warmup":park.diagnostics().get("warm_white_minibus",{}),
		"strict":strict,"engine":Engine.get_version_info().string}))
	game.soundscape.shutdown()
	var finish:=Time.get_ticks_msec()+1600
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<finish:await process_frame
	game.queue_free()
	await process_frame
	quit(0 if passed else 1)
