extends SceneTree
## Actual assembled main scene: no stand-in stream, save system or role bridge.
const Scene=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
var game:Node3D
var checks:Array=[]
func _initialize() -> void:_run.call_deferred()
func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail});print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func frames(count:int) -> void:
	for i in count:await physics_frame
func wait_for(condition:Callable,seconds:=20.0) -> bool:
	var end:=Time.get_ticks_msec()+int(seconds*1000)
	while not condition.call() and Time.get_ticks_msec()<end:await process_frame
	return condition.call()
func _run() -> void:
	game=Scene.instantiate();game.inspection=true;root.add_child(game);game.frame_sampling_active=false
	await frames(15)
	var fauna:Node3D=game.get("rural_fauna")
	check("assembled main creates one persistent four-goat manager",fauna!=null and fauna.records.size()==4 and get_nodes_in_group("orom_fauna_manager").size()==1)
	if fauna==null:await finish();return
	check("coast cold start does not allocate pasture physics",fauna.bodies.is_empty() and fauna._refuge==null)
	var first:Dictionary=game.world_save.capture_state()
	check("atomic world checkpoint includes strictly validated fauna",first.get("rural_fauna") is Dictionary and first.rural_fauna.goats.size()==4 and game.world_save._valid(first))
	var original:Dictionary=fauna.capture_state();var forged:=first.duplicate(true)
	forged.rural_fauna.goats[2].thirst=2.0
	check("invalid optional fauna cannot partially alter a world restore",not game.world_save.restore_state(forged) and game.world_save._pending.is_empty() and var_to_bytes(original)==var_to_bytes(fauna.capture_state()))
	var old:=first.duplicate(true);old.erase("rural_fauna")
	check("older version2 saves without the optional fauna field still validate",game.world_save._valid(old))
	# Disclosed fixture relocation: production stream must prepare collision
	# before the player is released. Animals themselves are never repositioned.
	game.player.set_physics_process(false)
	game.player.global_position=Vector3(360,Layout.walk_height(360,1388)+.06,1388)
	game._update_rural_observers()
	check("actual streamed collision is ready at the new pasture observer",await wait_for(func():return game.world_stream.is_area_ready(game.player.position,3),25))
	game.player.last_safe_position=game.player.global_position;game.player.reset_motion();game.player.set_physics_process(true)
	check("human observer activates exactly four bodies and the real refuge",await wait_for(func():return fauna.bodies.size()==4 and fauna._refuge!=null,15),fauna.diagnostics())
	await frames(35)
	var skins:=true
	for body in fauna.bodies.values():skins=skins and body.skeleton!=null and body.skeleton.get_bone_count()==15 and body.is_on_floor()
	check("all integrated skins stand on the actual streamed terrain",skins)
	var roofs:=true
	for i in 4:roofs=roofs and fauna.has_physical_roof(fauna.shelter_point(i))
	check("all integrated shelter places have physical roof coverage",roofs)
	var snapshot:Dictionary=fauna.capture_state()
	check("integrated fauna payload is below8KB and keeps all identities",var_to_bytes(snapshot).size()<8192 and fauna.valid_state(snapshot),var_to_bytes(snapshot).size())
	fauna.role_changed(true);await frames(20)
	var passive:=true
	for body in fauna.bodies.values():passive=passive and body.replica and body.collision_layer==0 and body.collision_mask==0
	var clock:float=fauna.clock;await frames(15)
	check("replica mode has visual bodies without authoritative physics or time",passive and fauna.clock==clock)
	fauna.role_changed(false);await frames(20)
	check("returning offline materializes only four authoritative bodies",fauna.bodies.size()==4 and get_nodes_in_group("orom_rural_goat").size()==4)
	# Disclosed state fixture at the actual production stream bank. The same
	#2m streamed collision used by gameplay, rather than the1m unit terrain,
	# must support walking and real muzzle contact before needs can decrease.
	game.climate.elapsed_seconds=(34.15-game.Climate.START_HOUR)*60;game._update_climate(0)
	var bank:Dictionary=fauna.default_state();bank.clock=200.0
	for row:Dictionary in bank.goats:
		row.goal=fauna.drink_point(row.index);row.position=fauna.ground(row.goal+Vector3(-2,0,0))
		row.state="drink";row.arrived=false;row.thirst=.92;row.yaw=-PI*.5;row.until=260.0
	check("production bank fixture waits for the actual streamed collision",await wait_for(func():return game.world_stream.is_area_ready(bank.goats[0].position,4),15))
	fauna.restore_state(bank)
	await frames(650)
	var contact:=true;var mouths:Array=[]
	for row:Dictionary in fauna.records:
		var animal:CharacterBody3D=fauna.bodies.get(row.id)
		var mouth:Vector3=animal.muzzle_position() if animal!=null else Vector3.INF
		mouths.append({"id":row.id,"mouth":mouth,"water":Layout.water_height(mouth.x,mouth.z),"thirst":row.thirst,"on_floor":animal.is_on_floor() if animal!=null else false})
		contact=contact and animal!=null and animal.is_on_floor() and row.arrived and fauna._water_contact(row) and float(row.thirst)<.80
	check("all four actual streamed-bank goats drink only at physical muzzle contact",contact,mouths)
	game.player.set_physics_process(false);game.player.position=Vector3(0,8,20);game._update_rural_observers()
	check("leaving the pasture releases all its physical bodies and shelter",await wait_for(func():return fauna.bodies.is_empty() and fauna._refuge==null,8))
	game.player.reset_motion();game.player.set_physics_process(true)
	check("real old-save migration is accepted",game.world_save.restore_state(old))
	check("migration completes through the production terrain-ready path",await wait_for(func():return game.world_save._pending.is_empty(),20))
	check("old save migration restores four default identities without duplicates",fauna.records.size()==4 and fauna.clock<2 and fauna.bodies.is_empty() and get_nodes_in_group("orom_rural_goat").is_empty())
	await finish()
func finish() -> void:
	var failed:int=checks.filter(func(row):return not row.passed).size()
	var file:=FileAccess.open("res://build/rural-fauna-world.json",FileAccess.WRITE);file.store_string(JSON.stringify({"checks":checks,"failed":failed,"scope":"Fresh recovered assembled main scene; staged player travel, actual stream/skins/save/roof/role transitions"},"  "));file.close()
	game.queue_free();await frames(18)
	print("OROM_RURAL_FAUNA_WORLD_OK checks=",checks.size()," failures=",failed);quit(0 if failed==0 else 1)
