extends SceneTree
## Two separate native processes exercise the real assembled world checkpoint.
const Scene=preload("res://game/main.tscn")
const Save=preload("res://game/world_save.gd")
const Layout=preload("res://game/rural_layout.gd")
var game:Node3D
var checks:Array[Dictionary]=[]
var phase:="write"
const PATH:="user://OROM-cold-save-qa.save"
func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():phase=OS.get_cmdline_user_args()[0]
	_run.call_deferred()
func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frames(n:int) -> void:
	for i in n:await physics_frame
func _run() -> void:
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	var save:Node=game.world_save;save.path=PATH;save.enabled=false
	await frames(12)
	if phase=="write":
		var source:Dictionary=save.capture_state()
		check("assembled initial product produces a strictly valid world",save._valid(source))
		check("initial checkpoint includes four valid persistent goat identities",source.rural_fauna.goats.size()==4 and game.rural_fauna.valid_state(source.rural_fauna))
		# A distant saved visit must prepare real ground before the capsule moves.
		source.player.position=Vector3(-250,34.08,800);source.player.yaw=.62
		source.time=144.0
		check("valid distant-world restore is accepted",save.restore_state(source))
		var deadline:=Time.get_ticks_msec()+24000
		while not save._pending.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
		check("terrain is loaded before a distant capsule is restored",save.restores==1 and game.world_stream.is_area_ready(game.player.position,6) and game.player.position.distance_to(source.player.position)<.18,save.diagnostics())
		deadline=Time.get_ticks_msec()+25000
		while (not game.rural_world.sites.has("bogiston") or not game.rural_life.near_sites.has("bogiston")) and Time.get_ticks_msec()<deadline:await process_frame
		check("physical village and its six inhabitants rehydrate at the visit",game.rural_world.sites.has("bogiston") and game.rural_life.near_sites.has("bogiston"),game.rural_life.diagnostics())
		if game.rural_world.sites.has("bogiston"):game.rural_world.sites.bogiston.doors[0]._set_open(true,1000)
		var car:RigidBody3D=game.products.fleet[3]
		car.set_guest_access(true)
		check("real bounded pickup cargo is accepted",car.restore_cargo_manifest([{"slot":0,"item_id":"save_produce","label":"Зардолу","mass_kg":120.0}]))
		game.rural_fauna.records[1].thirst=.72 # Distinct fixture value must cross a real cold-process boundary.
		save.enabled=true
		check("first atomic production world file is written",save.save_now()==OK,save.last_error)
		var captured:Dictionary=Save.read_file(PATH)
		check("written state includes doors, cargo, families and actual body pose",captured.size()>8 and captured.cars[3].cargo.size()==1 and captured.rural_world.doors.bogiston[0] and captured.rural_life.records.size()==12)
		check("actual file contains the distinct flock need and all four identities",captured.rural_fauna.goats.size()==4 and is_equal_approx(float(captured.rural_fauna.goats[1].thirst),.72))
		check("a second commit preserves a verified previous backup",save.save_now()==OK and not Save.read_file(PATH+".bak").is_empty())
		var old_bytes:=FileAccess.get_file_as_bytes(PATH)
		save._session_changed("connecting","")
		check("network guest cannot overwrite private offline world",save.save_now()==ERR_UNAVAILABLE and FileAccess.get_file_as_bytes(PATH)==old_bytes)
		save._remote=false;save._offline={};save.enabled=false
		var forged:=captured.duplicate(true);forged.cars[0].id="another_vehicle"
		check("foreign vehicle identity is rejected before changing the world",not save.restore_state(forged) and save._pending.is_empty())
		forged=captured.duplicate(true);forged.rural_world.doors["unknown_house"]=[true]
		check("unknown persistent door identity is rejected atomically",not save.restore_state(forged))
		forged=captured.duplicate(true);forged.player.position=Vector3(INF,0,0)
		check("nonfinite persistent coordinates cannot reach physics",not save.restore_state(forged))
		forged=captured.duplicate(true);forged.rural_fauna.goats[0].id="foreign_flock"
		check("foreign persistent animal identity rejects the whole save before changes",not save.restore_state(forged) and save._pending.is_empty())
		forged=captured.duplicate(true);forged.rural_fauna.goats[0].position=Vector3(NAN,80,1380)
		check("nonfinite animal coordinates cannot enter a restored world",not save.restore_state(forged) and save._pending.is_empty())
		forged=captured.duplicate(true);forged.rural_fauna.goats[0].arrived="true"
		check("animal booleans are strictly decoded without coercion",not save.restore_state(forged) and save._pending.is_empty())
		# Intentionally corrupt the latest commit; the second process must really
		# use the prior verified atomic backup, not an in-memory Dictionary.
		var corrupt:=old_bytes;corrupt[corrupt.size()-7]^=0x20
		var file:=FileAccess.open(PATH,FileAccess.WRITE);file.store_buffer(corrupt);file.close()
		check("corrupt payload fails SHA256 integrity while backup survives",Save.read_file(PATH).is_empty() and not Save.read_file(PATH+".bak").is_empty())
	else:
		var source:=Save.read_file(PATH)
		check("new native process observes corrupted latest file",source.is_empty())
		if source.is_empty():source=Save.read_file(PATH+".bak")
		check("new process recovers a verified backup from disk",not source.is_empty() and save._valid(source))
		check("cold backup is restored through production ground preparation",save.restore_state(source))
		var deadline:=Time.get_ticks_msec()+24000
		while not save._pending.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
		check("cold player pose and terrain are coherent",save.restores==1 and game.player.position.distance_to(source.player.position)<.24 and game.world_stream.is_area_ready(game.player.position,6))
		check("cold pickup cargo and owner loan survive",game.products.fleet[3].cargo_manifest().size()==1 and game.products.fleet[3].guest_access and absf(game.products.fleet[3].mass-2370)<.1)
		check("households and job resource stock survive the cold process",game.rural_life.families.size()==6 and game.rural_life.services.size()==2 and game.rural_life.records.size()==12)
		deadline=Time.get_ticks_msec()+25000
		while not game.rural_world.sites.has("bogiston") and Time.get_ticks_msec()<deadline:await process_frame
		check("unloaded house restores its real saved door",game.rural_world.sites.has("bogiston") and game.rural_world.sites.bogiston.doors[0].is_open)
		check("fresh process restores four goat identities and their saved need",game.rural_fauna.records.size()==4 and absf(float(game.rural_fauna.records[1].thirst)-float(source.rural_fauna.goats[1].thirst))<.02)
		check("distant restored goats remain logical without duplicate physical bodies",game.rural_fauna.bodies.is_empty() and get_nodes_in_group("orom_rural_goat").is_empty())
		check("fauna time resumes from actual file without resetting the flock",game.rural_fauna.clock>=source.rural_fauna.clock and game.rural_fauna.clock-source.rural_fauna.clock<5.0)
		check("offline restore opens neither socket nor microphone",game.products.lan.state=="offline" and game.products.lan._mic_player==null and not game.products.lan.microphone_enabled)
	var ok:=checks.all(func(item):return item.passed)
	var file:=FileAccess.open("res://build/world-save-"+phase+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":ok,"phase":phase,"checks":checks},"\t"));file.close()
	save.enabled=false;game.queue_free();await frames(14)
	print("OROM_WORLD_SAVE_"+("OK" if ok else "FAIL")+" phase="+phase)
	quit(0 if ok else 1)
