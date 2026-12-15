extends SceneTree
const Scene = preload("res://game/main.tscn")
var game
var actor
var checks: Array[Dictionary] = []
var failed := false
var render := false

func _initialize() -> void: _run.call_deferred()
func frames(n: int) -> void:
	for i in n: await physics_frame

func check(label: String, ok: bool, detail: Variant = "") -> void:
	failed = failed or not ok
	checks.append({"test":label, "passed":ok, "detail":detail})
	print(("PASS " if ok else "FAIL ") + label + " " + str(detail))

func aim(x: float, z: float, heading := PI, pitch := -0.11) -> void:
	actor.position = Vector3(x, game._shore_height(x,z)+0.06, z)
	actor.velocity = Vector3.ZERO
	actor.yaw = heading
	actor.pitch = pitch
	actor.pivot.rotation.y = heading
	actor.pivot.rotation.x = pitch
	await frames(12)
	game._update_climate(0.0)
	game.interaction.refresh_context()

func _run() -> void:
	root.size = Vector2i(1280,720)
	render = "--capture" in OS.get_cmdline_user_args()
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	actor = game.player
	game.set_process(false)
	game.life.save_enabled = false
	for npc in game.life.humans: npc.set_physics_process(false)
	game._update_climate(1.0)
	var lodge = game.lodges
	check("three cabins, six beds, nine independent sliding doors",lodge.cabins.size()==3 and lodge.rooms.size()==6 and lodge.doors.size()==9)
	actor.first_person = true
	actor.spring_arm.spring_length = 0
	game.controls.hud_visible = false
	if render:
		await aim(-2.6,7.3,PI-0.25,0.025)
		await game._capture("lodges")
		game._update_climate(60*13)
		await frames(6)
		await game._capture("lodges-night")
	var door = lodge.doors[5]
	var x:float = door.global_position.x
	await aim(x,16.34)
	check("entry proposes only the near door",game.interaction.target==door and game.interaction.action==&"door_open",game.interaction.action)
	game._test_key(KEY_W,true)
	await frames(44)
	game._test_key(KEY_W,false)
	await frames(12)
	check("closed door physically blocks entry",actor.position.z<17.61 and actor.position.z>17.29,actor.position)
	# Back up until the handle is in view.
	await aim(x,16.33)
	game._test_key(KEY_E,true)
	game._test_key(KEY_E,false)
	await frames(16)
	check("door glides after confirmation",door.is_open and door.fraction>0.1 and door.fraction<0.9,door.fraction)
	await frames(30)
	game._test_key(KEY_W,true)
	await frames(46)
	game._test_key(KEY_W,false)
	await frames(13)
	check("walking through keeps the floor and indoor state",actor.position.z>17.9 and lodge.cabin_index(actor.position)==1 and actor.is_on_floor(),actor.position)
	door.auto_close=0.01
	await frames(10)
	check("a body at the sill prevents automatic closure",door.is_open and door.fraction==1.0,actor.position)
	game._test_key(KEY_W,true)
	await frames(38)
	game._test_key(KEY_W,false)
	await frames(72)
	check("leaf closes after the hall clears",not door.is_open and door.fraction==0.0 and actor.position.z>18.9,actor.position)
	if render:
		await aim(x+0.06,18.54,PI+0.4,-0.115)
		await game._capture("hall")
	for index in lodge.doors.size():
		var leaf = lodge.doors[index]
		var p: Vector3 = leaf.global_position
		await aim(p.x,p.z-1.29,PI,-0.27)
		var focused:bool = game.interaction.target==leaf
		var confirmed:bool = game.interaction.execute(&"door_open")
		await frames(44)
		check("door %d slides with its collider"%(index+1), focused and confirmed and leaf.fraction==1.0 and absf(leaf.leaf.position.x)>1.5,[game.interaction.action,actor.position])
		if render and index==3:
			await aim(p.x-0.22,p.z-0.39,PI+0.17,-0.21)
			await game._capture("bedroom")
		leaf.auto_close=0.01
		if render and index==3: await aim(p.x,p.z-1.29)
		await frames(48)
	check("all nine passages clear and re-latch",lodge.doors.all(func(d): return not d.is_open and d.fraction==0.0))
	# A closed room cannot offer a bed through a wall.
	await aim(-7,20.44,PI,-0.60)
	check("no sitting through a closed door",game.interaction.action!=&"sit")
	game.climate.elapsed_seconds = 840.0
	game._update_climate(0.0)
	check("room lights follow the observer at night",lodge.lights.any(func(light): return light.visible and light.get_meta("inside") and light.light_energy>1.5))
	game.climate.elapsed_seconds = 258.0
	game._update_climate(0.0)
	check("room uses indoor ambience",game.life.rain > 0.68 and game.soundscape.indoor and not game.atmosphere.rain.visible)
	game.queue_free()
	await process_frame
	var output:=FileAccess.open("res://build/lodges.json",FileAccess.WRITE)
	output.store_string(JSON.stringify({"passed":not failed,"checks":checks},"\t"))
	output.close()
	if not failed: print("OROM_LODGES_OK")
	quit(1 if failed else 0)
