extends SceneTree
## The printed count is actual normal Main bodies, never test-spawned cars.
const Main=preload("res://game/main.tscn")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Rural=preload("res://game/rural_layout.gd")
const BirdSenses=preload("res://game/fauna_quality_bird_senses.gd")
var game:Node3D
var witnessed:Dictionary={}
var kinds:Dictionary={}
var failures:Array=[]
var parked:Node3D
var max_live:=0

func _initialize()->void:_run.call_deferred()

func frames(count:int)->void:
	for _i in count:await physics_frame

func phase(at:Vector3)->void:
	# Each neighborhood uses one fresh visitor start on native ground. Cars
	# are never placed, activated, poked or counted directly by the fixture.
	game.player.set_physics_process(false)
	game.player.enabled=false
	game.player.position=Vector3(at.x,Rural.walk_height(at.x,at.z)+.10,at.z)
	game.player.reset_motion()
	game._update_rural_observers()

func snapshot()->void:
	var state:Dictionary=parked.diagnostics()
	max_live=maxi(max_live,state.resident.size())
	for car in get_nodes_in_group("orom_vehicle"):
		if not is_instance_valid(car) or not car is RigidBody3D:continue
		var id:=str(car.get_meta("vehicle_id",""))
		if id.is_empty() or not car.is_inside_tree():continue
		var kind:=str(car.get_meta("vehicle_kind","suv"))
		var added:=id.begins_with("pool_")
		if added:
			if id not in state.resident or not car.freeze or not game.world_stream.is_ground_ready(car.position):
				continue
			if car.doors.size()!=6 or not car.guest_access or car.occupants.size()>0:
				failures.append("nonusable pooled body "+id)
				continue
		witnessed[id]=kind
		kinds[kind]=true

func _run()->void:
	var stage:bool="--allow-pending-truck" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	Engine.max_fps=0
	parked=game.products.parking
	var original:=Array(game.products.fleet).map(func(car):return str(car.get_meta("vehicle_id","")))
	if original!=["beach","family_01_car","family_03_car","bogiston_pickup"]:
		failures.append("legacy identities or slots changed "+str(original))
	if game.world_save.diagnostics().disk_write_blocked:
		failures.append("trusted fleet persistence refused the real catalog")
	var offered:Array[Dictionary]=Catalog.specs().definitions
	for row in offered:
		var bay:Vector2=row.at
		var expected:String=row.id
		if witnessed.has(expected):continue
		phase(Vector3(bay.x+7,0,bay.y-9))
		var deadline:=Time.get_ticks_msec()+5800
		while not witnessed.has(expected) and Time.get_ticks_msec()<deadline:
			await process_frame
			snapshot()
		if not witnessed.has(expected):
			failures.append({"missing":expected,"state":parked.diagnostics()})
			print("missing actual vehicle ",expected," ",parked.diagnostics())
		else:
			print("witness ",expected," ",witnessed[expected])
	var by_map:=0
	var unique:Dictionary={}
	for point in game.products.phone.map_points():
		if not str(point.id).begins_with("vehicle:pool_"):continue
		by_map+=1
		unique[point.id]=true
	var total:=19 if stage else 21
	var categories:=6 if stage else 7
	if witnessed.size()!=total or kinds.size()!=categories or by_map!=total-4 or unique.size()!=by_map:
		failures.append("missing ordinary bodies, types or stable map IDs")
	if max_live>4 or parked.diagnostics().detaches<8:
		failures.append("parked residency did not stay bounded")
	var former:Array=[]
	for car in get_nodes_in_group("orom_vehicle"):
		if str(car.get_meta("vehicle_id","")).begins_with("pool_"):former.append(car)
	var hosted:int=game.products.lan.host("Local fleet QA",40413)
	if hosted!=OK or game.products.fleet.size()!=4:
		failures.append("ordinary LAN host start did not preserve legacy fleet")
	await frames(8)
	if not game.products.lan.is_host() or not parked.diagnostics().resident.is_empty():
		failures.append("additional offline body entered a LAN authority session")
	if former.is_empty() or former.any(func(car):return is_instance_valid(car)):
		failures.append("parked bodies retained after ordinary group cleanup")
	var observer:=Node3D.new()
	game.add_child(observer)
	observer.set_process(true)
	var senses:=BirdSenses.new()
	senses.setup(observer,777,0.0)
	var tested:=senses.perceive(1.0,.7,null,former)
	if tested.is_empty() or tested.get("vehicle_count",-1)!=0:
		failures.append("freed fleet cache reaches wildlife perception work")

	print("OROM_FLEET_WORLD ",JSON.stringify({"passed":failures.is_empty(),"live_extras_cap":max_live,
		"witnessed":witnessed,"types":kinds.keys(),"map_count":by_map,"staged_only":stage,
		"failures":failures,"metrics":parked.diagnostics()}))
	game.products.lan.leave()
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1600
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:
		await process_frame
	game.queue_free()
	await frames(12)
	quit(0 if failures.is_empty() else 1)
