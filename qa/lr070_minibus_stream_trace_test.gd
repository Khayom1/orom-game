extends SceneTree
## Match this exact trace byte for byte between #38 and the candidate.
## Scenario relocates visitor at region starts only; actual Main admits,
## settles and retires all cars without direct fixture vehicle spawning.
const Main=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const ROUTE:=["pool_sarband_02","pool_bogiston_03","pool_chashma_03","pool_bogiston_03","pool_sarband_02"]
const COMPANIONS:={"pool_sarband_02":["pool_sarband_01"],"pool_bogiston_03":[],"pool_chashma_03":["pool_chashma_02"]}
const LABELS:=["first_process_cold","first_beige_after_white","new_site_known_white","beige_return","white_return"]
var game:Node3D
var parking:Node3D
var _began:int
var _frame_before:=0
var _memory_peak:=0
var _frames:Array[int]=[]
var _fresh:Dictionary={}
var _all_attaches:Array[Dictionary]=[]
var _receipts:Array[Dictionary]=[]
var _failed:Array[String]=[]

func _initialize()->void:
	_began=Time.get_ticks_usec()
	_run.call_deferred()

func _frame()->void:
	var t:=Time.get_ticks_usec()
	if _frame_before>0:_frames.append(t-_frame_before)
	_frame_before=t
	_memory_peak=maxi(_memory_peak,int(Performance.get_monitor(Performance.MEMORY_STATIC)))

func _on_attach(car:RigidBody3D)->void:
	var cost:int=parking._build_peak_usec
	parking._build_peak_usec=0 # Test telemetry only; world logic never reads it.
	var id:=str(car.get_meta("vehicle_id",""))
	var row:={"id":id,"kind":str(car.get_meta("vehicle_kind","")),"attach_usec":cost,"at_usec":Time.get_ticks_usec()}
	_fresh[id]=row
	_all_attaches.append(row)

func _metric(data:Array[int],q:float)->int:
	if data.is_empty():return -1
	var sort:=data.duplicate()
	sort.sort()
	return sort[clampi(ceili(sort.size()*q)-1,0,sort.size()-1)]

func _validate_set(want:Array[String])->bool:
	for key:String in _fresh:
		if key not in want:return false
	return true

func _complete(want:Array[String])->bool:
	for id:String in want:
		if not _fresh.has(id):return false
	return true

func _run()->void:
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	var start:=Time.get_ticks_usec()-_began
	Engine.max_fps=0
	game.frame_sampling_active=false
	parking=game.products.parking
	parking.attached.connect(_on_attach)
	process_frame.connect(_frame)
	var sites:Dictionary={}
	for bay in Catalog.BAYS:sites[bay.id]=bay.at
	for route_i in ROUTE.size():
		var id:String=ROUTE[route_i]
		var want:Array[String]=[id]
		want.append_array(COMPANIONS[id])
		var residents:Array=parking.diagnostics().resident
		var already:=false
		for key:String in want:
			if key in residents:already=true;break
		if already:
			_failed.append("not cold on expected target/auxiliary re-entry: "+id);break
		_fresh.clear()
		var origin:Vector2=sites[id]+Vector2(8,-10)
		game.player.set_physics_process(false)
		game.player.enabled=false
		game.player.position=Vector3(origin.x,Rural.walk_height(origin.x,origin.y)+.1,origin.y)
		game.player.reset_motion()
		var t:=Time.get_ticks_usec()
		game._update_rural_observers()
		var deadline:=t+7500000
		while not _complete(want) and _validate_set(want) and Time.get_ticks_usec()<deadline:
			await process_frame
		var witness:Dictionary=_fresh.get(id,{})
		if not _validate_set(want) or not _complete(want):
			_failed.append("unexpected or missing real attachment set: "+id+" "+str(_fresh.keys()));break
		if witness.is_empty() or witness.kind!="minibus" or witness.attach_usec<1:
			_failed.append("missing real paired minibus attach: "+id);break
		var auxiliaries:Array[Dictionary]=[]
		for neighbor:String in COMPANIONS[id]:
			var received:Dictionary=_fresh[neighbor]
			if received.kind!="sedan" or received.attach_usec<1:
				_failed.append("expected a real auxiliary sedan: "+neighbor);break
			auxiliaries.append({"id":neighbor,"kind":received.kind,"arrival_usec":received.at_usec-t,
				"attach_usec":received.attach_usec})
		if not _failed.is_empty():break
		_receipts.append({"id":id,"class":"minibus","phase":LABELS[route_i],"arrival_usec":witness.at_usec-t,
			"target_attach_usec":witness.attach_usec,"matched_await_usec":Time.get_ticks_usec()-t,
			"auxiliary":auxiliaries})
		for _i in 14:await physics_frame
		if not _validate_set(want):
			_failed.append("unexpected post-gate attachment: "+id+" "+str(_fresh.keys()));break
	var full:=Time.get_ticks_usec()-_began
	var status:Dictionary=parking.diagnostics()
	if status.available_bays!=17 or status.resident_peak>4 or game.products.fleet.size()!=4:
		_failed.append("normal extra fleet cap/legacy fleet changed")
	var precise:Array[int]=[]
	for row in _receipts:precise.append(row.target_attach_usec)
	print("OROM_LR070_MINIBUS_STREAM ",JSON.stringify({"startup_usec":start,"startup_and_travel_usec":full,
		"visits":_receipts,"incidental_attach_log":_all_attaches,
		"frame_samples":_frames.size(),"wall_frame_median_usec":_metric(_frames,.5),
		"wall_frame_p95_usec":_metric(_frames,.95),"wall_frame_peak_usec":_metric(_frames,1),
		"target_attach_median_usec":_metric(precise,.5),"target_attach_peak_usec":_metric(precise,1),
		"engine_peak_static_bytes":_memory_peak,"parked_residency_peak":status.resident_peak,
		"failed":_failed,"scope":"native headless CPU wall-time proxy, not rendered FPS or device performance"}))
	game.soundscape.shutdown()
	var until:=Time.get_ticks_msec()+1700
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<until:await process_frame
	game.queue_free()
	await process_frame
	quit(0 if _failed.is_empty() and _receipts.size()==ROUTE.size() else 1)
