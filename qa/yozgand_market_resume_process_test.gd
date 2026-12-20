extends SceneTree
const Store := preload("res://game/yozgand/market_checkpoint.gd")
const Day := preload("res://game/yozgand/market_day.gd")

func _initialize() -> void: run.call_deferred()

func require(ok: bool, label: String) -> bool:
	if not ok:
		printerr("FAIL ", label)
		quit(1)
	return ok

func run() -> void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var game := current_scene
	var start := game.find_child("SoloButton",true,false) as Button
	if not require(is_instance_valid(start), "stock Solo button"): return
	var at := root.get_final_transform()*start.get_global_rect().get_center()
	for down in [true,false]:
		var e := InputEventScreenTouch.new()
		e.index=0
		e.position=at
		e.pressed=down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
	var session: CanvasLayer
	for _i in 1700:
		await process_frame
		session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active(): break
	if not require(is_instance_valid(session) and session.active(), "native Solo startup"): return
	var controller := session.world.get_node_or_null("DistrictMarketLife") as Node
	var saver := session.world.get_node_or_null("MarketCheckpoint") as Node
	if not require(is_instance_valid(controller) and is_instance_valid(saver), "stock Solo has one checkpoint"): return
	var clock: RefCounted = controller.get("clock")
	if "--write" in OS.get_cmdline_user_args():
		if not require(clock.payments==0 and clock.docket_day==-1, "isolated startup"): return
		# Drive the actual ledger through its events; UI taps are separately tested
		# in yozgand_market_day_test. No forged save fields here.
		clock.advance(511.-Day.START)
		var shift: Dictionary = Day.at(clock.now())
		if not require(clock.handle_docket(&"loader",shift)==&"accepted", "accepted"):
			return
		controller.market_docket_changed.emit()
		if not require(Store.read_file(Store.SAVE_PATH).docket_day==0, "accept persisted immediately"):
			return
		if not require(clock.handle_docket(&"seller",shift)==&"paid", "complete"):
			return
		controller.market_docket_changed.emit()
		var saved := Store.read_file(Store.SAVE_PATH)
		if not require(saved.payments==1 and saved.last_completion_day==0 and saved.docket_day==-1, "completion persisted immediately"): return
		print("MARKET_RESUME_WRITE PASS")
	else:
		if not require(clock.now()>=511 and clock.earned_somoni==12 and clock.payments==1 and clock.docket_day==-1, "fresh Solo process restores time, docket and earned result"):
			return
		var shift: Dictionary = Day.at(clock.now())
		if not require(clock.handle_docket(&"seller",shift)==&"market_open" and clock.payments==1, "completed receipt does not pay again after reopen"):
			return
		if not require(clock.handle_docket(&"loader",shift)==&"done_today", "same-day reissue blocked after reopen"):
			return
		print("MARKET_RESUME_READ PASS")
	quit()
