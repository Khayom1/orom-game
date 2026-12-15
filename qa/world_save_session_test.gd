extends SceneTree
## Reconstructed after executor loss from the observed Join/cancel regression.
## Real assembled scene, ENet status signals and atomic save files. Permission
## flags are deliberately staged; this does not claim owner-dialogue validation.
const Scene=preload("res://game/main.tscn")
const Save=preload("res://game/world_save.gd")
const PATH:="user://OROM-session-save-qa.save"
var game:Node3D
var checks:Array[Dictionary]=[]

func _initialize() -> void:
	_run.call_deferred()

func check(label:String,ok:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:await physics_frame

func _remove_test_files() -> void:
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(PATH+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH+suffix))

func _run() -> void:
	_remove_test_files()
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	var save:Node=game.world_save;save.path=PATH;save.enabled=false
	var products:Node=game.products
	var lan:Node=products.lan
	game.rural_life.delivery.enabled=false
	await frames(24)
	check("assembled private world is valid before a session",save._valid(save.capture_state()) and products.fleet.size()==4)
	products.fleet[1].set_guest_access(true)
	products.fleet[2].set_guest_access(false)
	products.fleet[3].set_guest_access(false)
	game.rural_life.inventory.bread=2
	check("offline accessor follows current permissions and rejects invalid indices",products.offline_vehicle_access(0) and products.offline_vehicle_access(1) and not products.offline_vehicle_access(2) and not products.offline_vehicle_access(-1) and not products.offline_vehicle_access(products.fleet.size()))
	save.enabled=true
	var initial_write:int=save.save_now()
	var original_bytes:=FileAccess.get_file_as_bytes(PATH)
	check("private baseline is atomically written to an actual file",initial_write==OK and not original_bytes.is_empty() and Save.read_file(PATH).cars[1].access,save.last_error)
	var original_fauna:Dictionary={}
	if game.get("rural_fauna")!=null:original_fauna=game.rural_fauna.capture_state().duplicate(true)
	var port:=35000+OS.get_process_id()%12000
	var joined:int=lan.join("127.0.0.1","Санҷиши бекоркунӣ",port)
	check("real ENet Join starts and resets live session permissions",joined==OK and lan.state=="connecting" and products._loan_session_active and not products.fleet[1].guest_access,joined)
	check("WorldSave captures pre-Join permission despite listener order",save._remote and not save._offline.is_empty() and save._offline.cars[1].access and not save._offline.cars[2].access and products.offline_vehicle_access(1))
	var fauna_preserved:bool=original_fauna.is_empty() or save._offline.get("rural_fauna",{})==original_fauna
	check("private inventory and optional fauna stay in the offline snapshot",save._offline.rural_life.inventory.bread==2 and fauna_preserved)
	check("connecting guest cannot overwrite the private save file",save.save_now()==ERR_UNAVAILABLE and FileAccess.get_file_as_bytes(PATH)==original_bytes)
	lan.leave()
	var deadline:=Time.get_ticks_msec()+30000
	while not save._pending.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
	check("cancelled Join restores the real world and its original loan",save.restores==1 and save._pending.is_empty() and products.fleet[1].guest_access and not products.fleet[2].guest_access and game.rural_life.inventory.bread==2 and game.world_stream.is_area_ready(game.player.global_position,6),save.diagnostics())
	var hosted:int=lan.host("Санҷиши мизбон",port)
	check("real Host keeps private permission while resetting live access",hosted==OK and lan.state=="hosting" and not products.fleet[1].guest_access and products.offline_vehicle_access(1),hosted)
	# Simulate an already host-authorized temporary session grant. No borrowing
	# RPC or owner validation is bypassed by production code under this test.
	products.fleet[2].set_guest_access(true)
	var captured:Dictionary=save.capture_state()
	check("host capture excludes a temporary grant and retains prior offline loan",products.fleet[2].guest_access and captured.cars[1].access and not captured.cars[2].access and not captured.cars[3].access)
	check("host can save its own world through the actual atomic writer",save.save_now()==OK,save.last_error)
	var stored:Dictionary=Save.read_file(PATH)
	check("persisted host file contains private access rather than network access",save._valid(stored) and stored.cars[1].access and not stored.cars[2].access and stored.rural_life.inventory.bread==2)
	lan.leave()
	await frames(3)
	check("leaving Host restores exact private loan flags",products.fleet[1].guest_access and not products.fleet[2].guest_access and not products.fleet[3].guest_access and not products._loan_session_active)
	check("session cleanup closes actual socket and microphone without pending restore",lan.state=="offline" and lan._enet==null and lan._mic_player==null and not lan.microphone_enabled and not save._remote and save._pending.is_empty() and save._valid(save.capture_state()))
	save.enabled=false
	game.soundscape.shutdown()
	deadline=Time.get_ticks_msec()+1000
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/world-save-session.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"scope":"Actual ENet Join cancellation, Host autosave and private-world restore; staged loan flags do not certify owner authorization","reconstructed_after_executor_loss":true},"\t"))
	_remove_test_files()
	game.queue_free();await frames(14)
	print("OROM_WORLD_SAVE_SESSION_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
