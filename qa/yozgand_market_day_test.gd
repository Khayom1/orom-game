extends SceneTree
const Day := preload("res://game/yozgand/market_day.gd")
const Checkpoint := preload("res://game/yozgand/market_checkpoint.gd")
var passed := 0
var failed := 0
var game: Node3D
var session: CanvasLayer
var director: Node3D
var changes := 0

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
func tap_desk() -> void:
	var at: Vector2 = session.visit_controls.action_centers()[&"context"]
	at = root.get_final_transform() * at
	for pressed in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 1; event.position = at; event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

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
	# Pure ledger boundaries, expiry-free, exactly-once rewards over midnight.
	check(clock.handle_docket(&"loader",Day.at(0))==&"shop_closed" and clock.docket_day<0,"closed shop makes no work")
	check(clock.handle_docket(&"loader",Day.at(476))==&"accepted" and clock.handle_docket(&"loader",Day.at(477))==&"carry","one optional accepted errand")
	check(clock.handle_docket(&"seller",Day.at(504))==&"wait_open" and clock.payments==0 and clock.docket_day==0,"arrival alone not enough to hand in")
	check(clock.handle_docket(&"seller",Day.at(1040))==&"wait_next" and clock.docket_day==0,"accepted docket can wait without penalty")
	check(clock.handle_docket(&"seller",Day.at(Day.DAY+523))==&"paid" and clock.earned_somoni==12 and clock.docket_day<0,"next-day payment remains possible")
	check(clock.handle_docket(&"seller",Day.at(Day.DAY+523))==&"market_open" and clock.payments==1,"double hand-in cannot credit twice")
	check(clock.handle_docket(&"loader",Day.at(Day.DAY+540))==&"done_today" and clock.handle_docket(&"loader",Day.at(2*Day.DAY+540))==&"accepted","no same-shift duplicate, fresh optional errand next day")
	var pure := Day.new()
	check(pure.handle_docket(&"dropbox",Day.at(1330))==&"empty_hands" and pure.payments==0, "empty after-hours box has no payment")
	check(pure.handle_docket(&"loader",Day.at(500))==&"accepted", "received pure test docket")
	check(pure.handle_docket(&"dropbox",Day.at(570))==&"daytime_counter" and pure.docket_day==0, "public hours keep original clerk route")
	check(pure.handle_docket(&"dropbox",Day.at(Day.DAY+368))==&"paid_dropbox" and pure.earned_somoni==12, "carried docket also accepted before next dawn")
	check(pure.handle_docket(&"dropbox",Day.at(Day.DAY+369))==&"empty_hands" and pure.earned_somoni==12, "closed box accepts each docket only once")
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
	director.market_docket_changed.connect(func(): changes += 1)
	await frames(24)
	check(director.workers.is_empty(),"no bodies in distant districts")
	seek(476)
	var shop: PackedVector3Array = director.anchors[&"loader"]
	place(shop[1]+Vector3(0,0,8))
	await frames(150)
	var loader := director.workers.get(&"loader") as CharacterBody3D
	if not check(is_instance_valid(loader),"shop worker spawned on real shop approach"): await end();return
	check(loader.is_on_floor() and loader.get_meta(&"market_duty")==&"loading" and loader.avatar.diagnostics().authored_skin,"loader grounded, loading and textured")
	var shop_desk: Vector3 = director.desk_position(&"loader")
	place(shop_desk + Vector3(0,0,1.30))
	await frames(24)
	check(session.visit_controls.context_action==&"district_market_docket" and "Гирифтани" in session.visit_controls.context_label,"existing touch context offers the task at the actual shop")
	check(director.clock.docket_day<0,"walking by does not accept anything")
	await tap_desk()
	check(director.clock.docket_day==0 and "Варақа гирифта шуд" in director._paper_notice.text,"actual down/up touch accepts without a new button")
	place(shop_desk+Vector3(0,0,8))
	# A stale proximity prompt must not act from 8 m even before HUD refresh.
	await tap_desk()
	await frames(18)
	check(session.visit_controls.context_action!=&"district_market_docket" and director.clock.payments==0 and director.clock.docket_day==0,"walking away clears prompt without changing the carried errand")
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
	var market_desk: Vector3 = director.desk_position(&"seller")
	# Approach from the open lane beside the seller's north/south walk,
	# rather than leaving the observation body blocking the way.
	var toward_gate := (bazaar[0]-market_desk).normalized()
	place(market_desk - Vector3(toward_gate.z,0,-toward_gate.x)*1.30)
	await frames(24)
	check(session.visit_controls.context_action==&"district_market_docket" and session.visit_controls.context_label=="Вазъи бозор","Panj gives local open-hours status")
	await tap_desk()
	check("08:30" in director._paper_notice.text and director.clock.earned_somoni==0 and director.clock.docket_day==0,"actual closed bazaar touch preserves the task and gives opening time")
	var was := seller.global_position
	seek(505);await frames(200)
	check(seller.get_meta(&"market_duty")==&"sorting" and seller.global_position.distance_to(was)>1.0 and seller.is_on_floor(),"arrival physically changes seller post")
	seek(511);await frames(200)
	check(director.state.stall_open and seller.get_meta(&"market_duty")==&"selling" and seller.global_position.distance_to(bazaar[2])<.55,"worker reaches selling post on foot")
	check("Супоридани" in session.visit_controls.context_label,"opening changes same context into hand-in")
	# Menu and stale actions cannot complete a task.
	session.visit_controls.menu_open = true
	session.visit_controls.action_requested.emit(&"district_market_docket")
	await frames(18)
	check(not director._paper_notice.visible and director.clock.docket_day==0,"menu blocks stale action and hides feedback")
	session.visit_controls.menu_open = false
	await frames(24)
	await tap_desk()
	check(director.clock.docket_day<0 and director.clock.earned_somoni==12 and "қабул шуд" in director._paper_notice.text,"actual Panj touch closes errand and gives 12")
	await tap_desk()
	check(director.clock.earned_somoni==12 and director.clock.payments==1,"repeated real touch cannot double pay")
	check(changes==2,"save hook signals only pickup and completion")
	# Put the stationary observer briefly on the short stock lane. No
	# movement trick, forced route, or turning off contact is permitted.
	place(bazaar[1].lerp(bazaar[2],.25))
	var min_gap := INF
	var max_step := 0.0
	var prior := seller.global_position
	var met_blocker := false
	seek(518)
	for _i in 115:
		await physics_frame
		var sep: Vector3 = seller.global_position-session.visitor.global_position
		var gap := Vector2(sep.x,sep.z).length()
		min_gap = minf(min_gap,gap)
		max_step = maxf(max_step,seller.global_position.distance_to(prior))
		prior = seller.global_position
		if gap < 1.10 and seller.destination.distance_to(bazaar[1]) < .05:
			met_blocker = true
	check(met_blocker and min_gap>=.56 and max_step<.18,"actual same-body encounters occupied lane without overlap/warp (%s m, %s m step)"%[min_gap,max_step])
	place(bazaar[1]+Vector3(0,0,8))
	await frames(115) # finish within the unchanged four-minute stock round
	check(seller.get_meta(&"market_duty")==&"selling" and seller.global_position.distance_to(bazaar[1])<.55,"removing lane blocker lets same seller reach stock during open hours")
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
	check(not director.workers.has(&"seller") and not director.workers.has(&"loader"),"off-shift market workers do not respawn; other civic shifts remain independent")
	# Make the next day's independent trip with actual touch and actual stock
	# collision. As in the daytime test, only the observer is placed at sites.
	var box := session.world.find_child("PanjInvoiceDropBox",true,false) as StaticBody3D
	if not check(is_instance_valid(box) and box.get_child_count()>=6,"real box exists on lazily mounted bazaar exterior"): await end(); return
	var slot_pos: Vector3 = director.desk_position(&"dropbox")
	var front := box.to_global(Vector3(0,0,1.22))
	var side_distance := Vector2(slot_pos.x-bazaar[0].x,slot_pos.z-bazaar[0].z).length()
	check(side_distance>3.8 and session.world.valid_visit_position(front),"pedestrian access does not occupy the actual seller lane")
	# The box is solid, not just an invisible coordinate trigger.
	var ray := PhysicsRayQueryParameters3D.create(front+Vector3.UP*.73,box.global_position+Vector3.UP*.73,1)
	check(box.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")==box,"physical box envelope intersects front ray")
	seek(Day.DAY+500);place(shop_desk+Vector3(0,0,1.3));await frames(30)
	await tap_desk()
	check(director.clock.docket_day==1 and director.clock.earned_somoni==12,"next day's real optional pickup preserves prior earnings")
	seek(Day.DAY+630);place(front);await frames(36)
	await tap_desk()
	check(director.clock.docket_day==1 and "фурӯшанда" in director._paper_notice.text,"ordinary market hours point to the clerk, no separate box payout")
	seek(Day.DAY+1130)
	place(market_desk - Vector3(toward_gate.z,0,-toward_gate.x)*1.30)
	await frames(36);await tap_desk()
	check(director.clock.earned_somoni==12 and "қуттии назди даромадгоҳ" in director._paper_notice.text,"closed counter says where to hand in, pays nothing")
	place(box.to_global(Vector3(0,0,-1.15)));await frames(32)
	check(not (director._advertised==&"dropbox"),"no access behind the physical box")
	place(front);await frames(36)
	check(director._advertised==&"dropbox" and "Гузоштани" in session.visit_controls.context_label and director.clock.docket_day==1,"closed box is reachable from the public entrance")
	await tap_desk()
	check(director.clock.docket_day<0 and director.clock.earned_somoni==24 and director.clock.payments==2 and changes==4 and "Варақа ба қуттӣ расид" in director._paper_notice.text,"real touch at closed box awards 12 immediately once")
	await tap_desk()
	check(director.clock.earned_somoni==24 and changes==4,"second touch leaves earnings and checkpoint notification unchanged")
	var saved := Checkpoint.read_file(Checkpoint.SAVE_PATH)
	check(not saved.is_empty() and saved.docket_day==-1 and saved.last_completion_day==1 and saved.payments==2,"closed hand-in reaches existing native Solo checkpoint")
	await end()
