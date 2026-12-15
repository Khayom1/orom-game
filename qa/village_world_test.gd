extends SceneTree
## Real main-scene integration across the old map boundary. No rendered FPS claim.
const Scene=preload("res://game/main.tscn")
const Shore=preload("res://game/shore.gd")
const Layout=preload("res://game/village_layout.gd")
var game: Node3D
var checks: Array[Dictionary]=[]
var failed:=false

func _initialize() -> void: _run.call_deferred()
func frames(count: int) -> void:
	for i in count: await physics_frame
func check(title: String, ok: bool, detail: Variant="") -> void:
	checks.append({"test":title,"passed":ok,"detail":detail})
	failed=failed or not ok
	print(("PASS " if ok else "FAIL ")+title+" "+str(detail))
func key(code: Key, pressed: bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code;event.pressed=pressed
	Input.parse_input_event(event);Input.flush_buffered_events()

func _run() -> void:
	# Recorded by unmodified 324d56b in Godot4.6.3, not recomputed by this test.
	var previous: Array=[[0,4,0.340369143199571],[-15,21,1.62],[-5,21,1.62],[5,21,1.62],[12,12.5,0.973732413178279],[0,44.5,3.57176949541966],[44,54,6.09069210912111],[-38,68,5.85713518997423],[0,73,4.3584780848899],[88,36,3.96725461524414]]
	var preserved:=true
	for point in previous: preserved=preserved and absf(Shore.height(point[0],point[1])-point[2])<0.00001
	check("previous beach cabins and driving-loop ground stay identical",preserved)
	var grade:=0.0
	for i in 168:
		var z:=74.0+i*0.25
		grade=maxf(grade,absf(Shore.height(0,z+.25)-Shore.height(0,z))/.25)
	check("actual approach has a continuous driveable grade",grade<0.24,grade)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	game.climate.elapsed_seconds=0;game._update_climate(0)
	await frames(75)
	check("main world contains original six guests and six household residents",game.life.humans.size()==6 and game.village.humans.size()==6)
	check("original three cars and a distinct rural pickup reach the product fleet",game.products.fleet.size()==4 and game.products.fleet[0].get_meta("vehicle_id")=="beach" and game.products.fleet[1].get_meta("vehicle_id")=="family_01_car" and game.products.fleet[2].get_meta("vehicle_id")=="family_03_car" and game.products.fleet[3].get_meta("vehicle_id")=="bogiston_pickup" and game.products.fleet[3].has_method("cargo_manifest"))
	var ray_errors: Array=[]
	var support:=true
	var space:=game.get_world_3d().direct_space_state
	for z in [76.0,82.0,89.0,96.0,105.0,114.0,120.0,131.0,153.0,181.0,198.0]:
		var expected:=Shore.height(0,z)
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0,expected+2,z),Vector3(0,expected-2,z),1))
		var error:=absf(hit.position.y-expected) if not hit.is_empty() else 99.0
		ray_errors.append({"z":z,"error":error})
		support=support and error<0.08
	check("rendered land has matching physical support beyond former boundary",support,ray_errors)
	game.player.global_position=Vector3(0,Shore.height(0,117)+.08,117)
	game.player.yaw=PI;game.player.pitch=0;game.player.reset_motion()
	await frames(12)
	var start: Vector3=game.player.global_position
	key(KEY_W,true)
	await frames(180)
	key(KEY_W,false)
	await frames(12)
	check("real player walks through old north boundary without invisible wall",game.player.global_position.z>122.0 and game.player.is_on_floor() and game.player.global_position.y>6.4,{"from":start,"to":game.player.global_position})
	var places: Array=game.products.phone.map_points()
	var ids:=[]
	var unique:={}
	for place in places:
		ids.append(str(place.id));unique[str(place.id)]=true
	check("phone map includes all homes teahouse and independently live cars",ids.has("village") and ids.has("teahouse") and ids.has("home_01") and ids.has("home_02") and ids.has("home_03") and ids.has("vehicle") and ids.has("vehicle:family_01_car") and ids.has("vehicle:family_03_car") and ids.size()==unique.size(),ids)
	var home: Dictionary=game.settlement.homes[0]
	var feet: Vector3=home.seats[0].feet
	game.player.global_position=feet+Vector3.UP*.04;game.player.reset_motion()
	await frames(10)
	game._update_climate(0)
	check("main recognises shelter and indoor camera in real village room",game.settlement.under_roof(game.player.global_position+Vector3.UP*.8) and game.player.indoors)
	check("indoor footsteps use wood and leave no sand footprints",game._foot_surface(feet)==&"wood")
	var tread:int=game.beach.cursor
	game._step(feet,&"ground",.35)
	check("interior step does not stamp outdoor sand pool",game.beach.cursor==tread)
	game.climate.elapsed_seconds=(23.0-game.Climate.START_HOUR)*60.0
	game._update_climate(0)
	await frames(20)
	var visible_lights:=0
	for light in game.settlement.lights:
		if light.visible:visible_lights+=1
	check("night home lighting follows climate and camera distance",visible_lights>0 and visible_lights<game.settlement.lights.size() and is_equal_approx(game.village.hour,23.0),{"visible":visible_lights,"total":game.settlement.lights.size()})
	check("offline expanded world opens neither network nor microphone",game.products.lan.state=="offline" and not game.products.lan.microphone_enabled and game.products.lan._mic_player==null)
	game.soundscape.enabled=true;game.soundscape.indoor=false
	game.player.global_position=Vector3(0,Shore.height(0,25),25)
	game.soundscape._process(4.0)
	var beach_volume:float=game.soundscape.nature.volume_db
	game.player.global_position=Vector3(0,6.5,154)
	game.soundscape._process(4.0)
	var village_volume:float=game.soundscape.nature.volume_db
	check("actual surf mixer recedes with inland village distance",village_volume<beach_volume-14.0,{"beach_db":beach_volume,"village_db":village_volume})
	# This fixture starts four real ambient streams in its final check. A pair
	# of fast scene frames can precede AudioServer's retirement tick. Explicit
	# shutdown must release them; the weakref gate fails if that does not occur.
	var retiring: int=game.soundscape.shutdown()
	var drain_start:=Time.get_ticks_msec()
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()-drain_start<1000:
		await process_frame
	check("all actual ambient playbacks retire after explicit scene shutdown",retiring>=4 and game.soundscape.playbacks_retired(),{"playbacks":retiring,"drain_ms":Time.get_ticks_msec()-drain_start})
	var report:={"passed":not failed,"engine":Engine.get_version_info().string,"scope":"Actual headless main-scene physics/input/climate/map integration, no rendering or hardware-performance claim","checks":checks}
	FileAccess.open("res://build/village-world.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	game.queue_free();await process_frame;await process_frame
	if not failed:print("OROM_VILLAGE_WORLD_OK")
	quit(1 if failed else 0)
