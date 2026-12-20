extends SceneTree
const Day := preload("res://game/yozgand/market_day.gd")
var passed := 0
var failed := 0
var game: Node3D
var session: CanvasLayer
var director: Node3D

func _initialize() -> void: run.call_deferred()
func check(ok: bool, title: String) -> bool:
	if not ok:
		printerr("MARKET_FAIL ",title)
		failed += 1
	else: passed += 1
	return ok
func frames(n: int) -> void:
	for _i in n: await physics_frame
func place(pos: Vector3) -> void:
	var foot := Vector3(pos.x,session.world.visit_floor_at(pos.x,pos.z)+.16,pos.z)
	session.visitor.reset_motion()
	session.visitor.global_position = foot
	session.visitor.last_safe_position = foot
	session.world.set_visit_focus(foot)
func seek(minute: int) -> void:
	director.clock.elapsed = float(minute - Day.START)
func end() -> void:
	print("DISTRICT_MARKET_DAY ",passed,"/",passed+failed)
	if is_instance_valid(game): game.queue_free()
	await process_frame
	quit(1 if failed else 0)

func run() -> void:
	var clock := Day.new()
	clock.advance(NAN);clock.advance(-20);clock.advance(INF)
	check(clock.now()==Day.START, "invalid time ignored")
	for _i in 36: clock.advance(.25)
	var other := Day.new();other.advance(9)
	check(clock.now()==other.now(), "frame subdivisions and time jumps resolve same state")
	var previous := false
	for d in 3:
		var normal := Day.at(d * 1440)
		var transitions := 0
		var consistent := true
		for m in 1440:
			var s := Day.at(d*1440+m)
			if s.stall_open and not previous: transitions += 1
			if s.stall_open and (s.cargo!=&"delivered" or m<s.arrival+Day.SORT): consistent=false
			previous=s.stall_open
		check(transitions==1 and consistent and normal.cargo==&"stored","one correct opening and lot each day %s"%d)
	check(Day.at(510).stall_open and not Day.at(1440+510).stall_open and Day.at(1440+522).stall_open,"extra loading delays downstream opening by 12 minutes")
	check(Day.at(479).loader==&"loading" and Day.at(480).cargo==&"in_transit" and Day.at(504).seller==&"sorting" and Day.at(1020).seller==&"off_shift","phase boundaries")
	root.size = Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame; await process_frame
	game = current_scene as Node3D
	var b := game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(b) and b.is_visible_in_tree(), "stock title Solo button"): await end(); return
	var point := root.get_final_transform()*b.get_global_rect().get_center()
	for pressed in [true,false]:
		var e := InputEventScreenTouch.new();e.index=0;e.position=point;e.pressed=pressed
		Input.parse_input_event(e);Input.flush_buffered_events()
		await process_frame
	for _i in 1600:
		await process_frame
		session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active():break
	if not check(is_instance_valid(session) and session.active(),"stock Solo running"): await end();return
	director=session.world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(director),"stock Solo mounted director"): await end();return
	await frames(24)
	check(director.workers.is_empty(),"no bodies in distant districts")
	seek(476)
	var shop: PackedVector3Array = director.anchors[&"loader"]
	place(shop[1]+Vector3(0,0,8))
	await frames(150)
	var loader := director.workers.get(&"loader") as CharacterBody3D
	if not check(is_instance_valid(loader),"shop worker spawned on real shop approach"): await end();return
	check(loader.is_on_floor() and loader.get_meta(&"market_duty")==&"loading" and loader.avatar.diagnostics().authored_skin,"loader grounded, loading and textured")
	var initial := loader.global_position
	seek(481);await frames(250)
	check(loader.is_on_floor() and loader.get_meta(&"market_duty")==&"shop_shift" and loader.global_position.distance_to(initial)>1.0,"same worker walks to new post after dispatch")
	var endpoint: Vector3 = session.world.panj.approach_origin
	place(endpoint)
	for _i in 320:
		await physics_frame
		if director.anchors.has(&"seller"): break
	if not check(director.anchors.has(&"seller"),"lazy Panj bazaar resolved"): await end();return
	var bazaar: PackedVector3Array = director.anchors[&"seller"]
	place(bazaar[1]+Vector3(0,0,8))
	seek(494);await frames(120)
	var seller := director.workers.get(&"seller") as CharacterBody3D
	if not check(is_instance_valid(seller),"Panj seller at real bazaar"): await end();return
	check(not director.workers.has(&"loader") and seller.is_on_floor() and seller.get_meta(&"market_duty")==&"awaiting_delivery","far loader released, seller still waiting")
	var was := seller.global_position
	seek(505);await frames(200)
	check(seller.get_meta(&"market_duty")==&"sorting" and seller.global_position.distance_to(was)>1.0 and seller.is_on_floor(),"arrival physically changes seller post")
	seek(511);await frames(200)
	check(director.state.stall_open and seller.get_meta(&"market_duty")==&"selling" and seller.global_position.distance_to(bazaar[2])<.55,"worker reaches selling post on foot")
	seek(518);await frames(150)
	check(seller.get_meta(&"market_duty")==&"selling" and seller.global_position.distance_to(bazaar[1])<.55,"seller walks back to check stock during open hours")
	seek(524);await frames(150)
	check(seller.global_position.distance_to(bazaar[2])<.55,"seller returns to the counter without a new spawn")
	place(endpoint+Vector3(0,0,140));await frames(30)
	check(director.workers.is_empty(),"distant stock held with no bodies")
	place(bazaar[1]+Vector3(0,0,8));await frames(60)
	seller=director.workers.get(&"seller") as CharacterBody3D
	check(is_instance_valid(seller) and seller.get_meta(&"market_duty")==&"selling" and director.state.stall_open,"return retains current consignment and trading shift")
	# The virtual phone uses the same time that actually opened the market.
	var phone = preload("res://game/phone.gd").new()
	phone.district_world = session.world
	var m := int(director.state.minute)
	check(phone.world_time()=="%02d:%02d"%[floori(m/60.0),posmod(m,60)],"existing phone clock shows Solo market simulation time")
	phone.district_world=null
	check(phone.world_time()=="08:12","archived / non-market override unchanged")
	phone.free()
	seek(1021);await frames(250)
	check(not director.state.stall_open and (not is_instance_valid(seller) or seller.get_meta(&"market_duty")==&"off_shift"),"end of trading triggers departure")
	place(endpoint+Vector3(0,0,140));await frames(36)
	place(bazaar[1]+Vector3(0,0,8));await frames(45)
	check(director.workers.is_empty(),"no midnight/off-shift worker respawned")
	await end()
