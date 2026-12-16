extends SceneTree
## Match this exact trace byte for byte between #38 and the candidate.
## Scenario relocates visitor at region starts only; actual Main admits,
## settles and retires all cars without direct fixture vehicle spawning.
const Main=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const ROUTE:=["pool_sarband_02","pool_bogiston_03","pool_chashma_03","pool_bogiston_03","pool_sarband_02"]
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
	var row:={"id":id,"kind":str(car.get_meta("vehicle_kind","")),"attach_usec":cost}
	_fresh[id]=row
	_all_attaches.append(row)

func _metric(data:Array[int],q:float)->int:
	if data.is_empty():return -1
	var sort:=data.duplicate()
	sort.sort()
	return sort[clampi(ceili(sort.size()*q)-1,0,sort.size()-1)]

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
	for id:String in ROUTE:
		if id in parking.diagnostics().resident:
			_failed.append("not a cold re-entry: "+id);break
		_fresh.erase(id)
		var origin:Vector2=sites[id]+Vector2(8,-10)
		game.player.set_physics_process(false)
		game.player.enabled=false
		game.player.position=Vector3(origin.x,Rural.walk_height(origin.x,origin.y)+.1,origin.y)
		game.player.reset_motion()
		var t:=Time.get_ticks_usec()
		game._update_rural_observers()
		while not _fresh.has(id) and Time.get_ticks_usec()-t<7500000:
			await process_frame
		var witness:Dictionary=_fresh.get(id,{})
		if witness.is_empty() or witness.kind!="minibus" or witness.attach_usec<1:
			_failed.append("missing real paired minibus attach: "+id);break
		_receipts.append({"id":id,"class":"minibus","arrival_usec":Time.get_ticks_usec()-t,
			"attach_usec":witness.attach_usec})
		for _i in 14:await physics_frame
	var full:=Time.get_ticks_usec()-_began
	var status:Dictionary=parking.diagnostics()
	if status.available_bays!=17 or status.resident_peak>4 or game.products.fleet.size()!=4:
		_failed.append("normal extra fleet cap/legacy fleet changed")
	var precise:Array[int]=[]
	for row in _receipts:precise.append(row.attach_usec)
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
