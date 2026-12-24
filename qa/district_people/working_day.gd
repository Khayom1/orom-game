extends SceneTree
## Stock title -> Solo touch. Observer/clock seek only; physics/poses/placement
## proceed through the production director. Emits per-slice evidence.
const S:=preload("res://game/people/district_schedule.gd")
var pass_count:=0
var fail_count:=0
var game:Node3D
var session:CanvasLayer
var director:Node3D
var market:Node3D
func _initialize()->void:run.call_deferred()
func check(ok:bool,message:String)->bool:
	if ok:pass_count+=1
	else:fail_count+=1;printerr("PEOPLE_FAIL ",message)
	return ok
func frames(n:int)->void:
	for i in n:await physics_frame
func finish()->void:
	print("PEOPLE_NATIVE ",pass_count,"/",pass_count+fail_count)
	if is_instance_valid(game):game.queue_free()
	await process_frame
	quit(1 if fail_count else 0)
func set_clock(m:int)->void:market.clock.elapsed=float(m-476)
func look_at_feet(v:Vector3)->void:
	var p:=Vector3(v.x,session.world.visit_floor_at(v.x,v.z)+.15,v.z)
	session.visitor.reset_motion();session.visitor.global_position=p;session.visitor.last_safe_position=p;session.world.set_visit_focus(p)
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame;game=current_scene
	var btn:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(btn) and btn.is_visible_in_tree(),"title button"):await finish();return
	var pt:=root.get_final_transform()*btn.get_global_rect().get_center()
	for press:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pt;e.pressed=press;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
	for i in 1800:
		await process_frame;session=game.get("session")
		if is_instance_valid(session) and not game._loading and session.active():break
	if not check(is_instance_valid(session) and session.active(),"go through native Solo"):await finish();return
	market=session.world.get_node_or_null("DistrictMarketLife")
	director=market.get_node_or_null("DistrictResidents") if market else null
	if not check(director!=null,"new canonical people director under stock market"):await finish();return
	var seen:={};var places:={};var collisions:=0;var origin_idle:=0;var forbidden:=0
	for minute in 1440:
		var occupied:={}
		for row:Dictionary in director.rows.values():
			var d:Dictionary=S.at(row,minute)
			if d.site.begins_with("home_"):origin_idle+=1
			if not d.has("profession"):continue
			if d.profession not in ["police","teacher","doctor","vendor","pharmacist","shopkeeper"]:forbidden+=1
			var k:="%s:%d"%[d.site,d.lane]
			if occupied.has(k):collisions+=1
			occupied[k]=row.id;seen[row.id]=d.profession;places[d.site]=true
	check(collisions==0,"all 1440 minutes assign at most one worker per station")
	check(origin_idle==0 and forbidden==0,"no off-duty gate crowds or unsupported occupations")
	check(seen.size()==S.POSTS.size(),"all named shifts reachable at least once")
	check(preload("res://game/yozgand/market_day.gd").at(575).water_keeper==&"off_shift","no phantom water guard")
	print("DUTY_CENSUS named=",seen.size()," tangible_sites=",places.size()," duplicate_minutes=",collisions)
	look_at_feet(session.world.panj.approach_origin);await frames(200)
	for sample:Array in [["y_shop",577],["y_school",510],["panj_school",501],["panj_pharmacy",560],["panj_pharmacy",889],["panj_shop",549],["panj_hospital",565],["panj_bazaar",521],["panj_reception",566],["y_clinic",575]]:
		var key:String=sample[0]
		if "--shops-first" in OS.get_cmdline_user_args() and key not in ["y_shop","y_school"]:break
		if not director.landmarks.has(key):check(false,"missing landmark "+key);continue
		var gate:Vector3=director.landmarks[key][0]
		look_at_feet(gate+Vector3(.75,0,.6))
		for i in 270:
			set_clock(sample[1]);await physics_frame
		var active:=[];var instances:=0
		for id:String in director.walkers:
			var a:CharacterBody3D=director.walkers[id]
			if a.site!=key or a.retiring or not S.POSTS.has(id):continue
			var pose:Node=a.body_art.find_child("CivicGesture",true,false) if a.body_art else null
			if a.is_on_floor() and pose:
				active.append([id,a.activity,snappedf(a.distance_walked,.01)])
				check(pose.kind not in ["exercise","lesson","clinic","desk","ledger"],"no forced book "+id)
				if a.site=="panj_bazaar" and a.activity=="stock_stall" and pose.kind=="basket":
					var old_id:=a.get_instance_id();var m:int=sample[1]+9
					for unused in 50:set_clock(m);await physics_frame
					if is_instance_valid(a) and a.get_instance_id()==old_id:
						check(a.activity=="sell_produce" and not pose.grip.visible,"same seller puts away basket")
				instances+=1
		print("DUTY_SITE ",key," ",active)
		if instances==0:
			for id:String in director.rows:
				var row:Dictionary=director.rows[id];var duty:Dictionary=director.duties.get(id,{"site":""})
				if duty.site==key and duty.has("profession"):
					var rail:PackedVector3Array=director._route(row,duty)
					var free_sample:=[]
					for pos:Vector3 in rail:free_sample.append(director.free_at(pos))
					print("DUTY_MISSING ",id," art=",row.art," route=",rail," free=",free_sample," walker=",director.walkers.has(id)," nearby=",director.walkers.keys())
		var leased_commuter:bool=key=="panj_pharmacy" and int(sample[1])==560 and director.taxi_claims.has("p016_n02")
		# The morning pharmacist can legitimately still be riding a real taxi
		# while this clock-seek harness repeatedly freezes 09:20. Duplicating
		# the same person at both locations would violate the identity lease.
		if leased_commuter:
			check(not director.walkers.has("p016_n02"),"rider not duplicated as a pharmacist")
			var helper:CharacterBody3D=market.workers.get(&"panj_pharmacy_assistant")
			var covering:bool=market.market_customers.pharmacy_needs_cover(market) and not market.market_customers.owns(&"panj_pharmacy_assistant")
			var inside_break_window:bool=market.market_customers._slot(1,market.state)>=0
			var correct_site:bool=is_instance_valid(helper) and helper.global_position.distance_squared_to(director.landmarks[key][0])<6.*6.
			check(inside_break_window and covering and correct_site and helper.is_on_floor(),"real pharmacy assistant remains at pharmacy through market break while pharmacist commutes")
			print("DUTY_MORNING_COVER assistant_grounded=",is_instance_valid(helper) and helper.is_on_floor()," post=",helper.global_position if is_instance_valid(helper) else Vector3.INF," covered=",covering)
			print("DUTY_IN_TRANSIT p016_n02 actual_taxi_lease=",leased_commuter)
		else:check(instances>0,"grounded on-shift physical actor at "+key)
	await finish()
