extends SceneTree
## Same whole-scene benchmark is copied unchanged onto the pinned pre-opt branch.
## Scenario starts relocate only the visitor, then use normal observer streaming.
const Main=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const ROUTE:=["pool_sarband_01","pool_bogiston_03","pool_orchard_03","pool_meadow_01",
	"pool_chashma_03","pool_orchard_01","pool_bogiston_03"]
var game:Node3D
var _began_at:int
var _last_frame:=0
var _samples:Array[int]=[]
var _builds:Array[Dictionary]=[]
var _by_visit:Array[Dictionary]=[]
var _memory_peak:=0
var _ready_usec:=0
var _known:Dictionary={}
var _failures:Array[String]=[]

func _initialize()->void:
	_began_at=Time.get_ticks_usec()
	_run.call_deferred()

func _frame()->void:
	var at:=Time.get_ticks_usec()
	if _last_frame!=0:_samples.append(at-_last_frame)
	_last_frame=at
	_memory_peak=maxi(_memory_peak,int(Performance.get_monitor(Performance.MEMORY_STATIC)))

func _new_body(car:RigidBody3D)->void:
	var elapsed:int=game.products.parking._build_peak_usec
	# This field tracks telemetry only. Reset between single admissions so
	# the original branch exposes the same per-attachment samples.
	game.products.parking._build_peak_usec=0
	_builds.append({"id":str(car.get_meta("vehicle_id","")),"kind":str(car.get_meta("vehicle_kind","suv")),
		"usec":elapsed,"baked":bool(car.get_meta("parking_art_template_used",false))})

func _percentile(data:Array[int],q:float)->int:
	if data.is_empty():return 0
	var values:=data.duplicate()
	values.sort()
	return int(values[clampi(ceili(q*values.size())-1,0,values.size()-1)])

func _metrics(data:Array[int])->Dictionary:
	return {"count":data.size(),"median_usec":_percentile(data,.50),"p95_usec":_percentile(data,.95),
		"max_usec":_percentile(data,1.0),"total_usec":data.reduce(func(sum,value):return sum+value,0)}

func _run()->void:
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	_ready_usec=Time.get_ticks_usec()-_began_at
	Engine.max_fps=0
	game.frame_sampling_active=false
	game.products.parking.attached.connect(_new_body)
	process_frame.connect(_frame)
	for bay in Catalog.BAYS:_known[bay.id]=bay
	for id:String in ROUTE:
		var row:Dictionary=_known[id]
		var at:Vector2=row.at+Vector2(8,-10)
		game.player.set_physics_process(false)
		game.player.enabled=false
		game.player.position=Vector3(at.x,Rural.walk_height(at.x,at.y)+.1,at.y)
		game.player.reset_motion()
		var started:=Time.get_ticks_usec()
		game._update_rural_observers()
		var arrived:=false
		while Time.get_ticks_usec()-started<8000000:
			if id in game.products.parking.diagnostics().resident:
				arrived=true
				break
			await process_frame
		_by_visit.append({"id":id,"visitable":arrived,"ready_usec":Time.get_ticks_usec()-started})
		if not arrived:_failures.append(id)
		for _i in 10:await physics_frame
	var state:Dictionary=game.products.parking.diagnostics()
	if state.has("art_templates"):
		if state.art_templates.request_peak>2 or state.art_templates.resident_peak>6:
			_failures.append("template residency exceeded the approved limit")
		for body in _builds:
			if body.kind in ["sedan","hatchback","minibus","light_truck"] and not body.baked:
				_failures.append("expected prebuilt template not used for "+body.id)
	var measured:Array[int]=[]
	for row in _builds:measured.append(row.usec)
	print("OROM_FLEET_ART_TRACE ",JSON.stringify({"engine":Engine.get_version_info().string,
		"startup_main_usec":_ready_usec,"total_usec":Time.get_ticks_usec()-_began_at,
		"main_frame_wall":_metrics(_samples),"construction":_metrics(measured),"incidents":_failures,
		"per_body":_builds,"visits":_by_visit,"engine_peak_static_bytes":_memory_peak,
		"residency":game.products.parking.diagnostics(),
		"scope":"Headless native CPU wall-clock samples; not rendered frame rates or handset timing."}))
	game.soundscape.shutdown()
	var end:=Time.get_ticks_msec()+1600
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<end:await process_frame
	game.queue_free()
	await process_frame
	quit(0 if _failures.is_empty() else 1)
