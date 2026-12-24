extends SceneTree
## Stock title -> Solo touch. Observer/clock seek only; physics/poses/placement
## proceed through the production director. Emits per-slice evidence.
const S:=preload("res://game/people/district_schedule.gd")
var notes:={}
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
	var homes:RefCounted=director.home_life;var cars:=S.Cars.owner_records()
	var original_hosts:={};var total_links:=0
	for h:Dictionary in homes.Homes.data:original_hosts[h.id]=h.neighbor
	var longer:={}
	for h:Dictionary in homes.all_sites():
		if original_hosts[h.id]!=h.neighbor:longer[h.zone]=int(longer.get(h.zone,0))+1;total_links+=1
	var routed:={};var done:=0;var collisions:=0;var bad_return:=0;var social_visits:=0;var closed_classes:=0
	for day in 14:
		var ab:=day*1440;var provisioned:={}
		for h:Dictionary in homes.all_sites():
			if int(h.visit_day)!=day%2:continue
			var t:Vector3i=homes.timing(h,ab+600)
			if t.y<=0:continue
			done+=1;var host:Dictionary=homes.homes[h.neighbor]
			var owner:Dictionary=cars.get(h.resident_id,{});var receiver:Dictionary=cars.get(host.resident_id,{})
			if not owner.is_empty() and t.x<owner.finish and t.z+t.y>owner.start:collisions+=1
			if not receiver.is_empty() and t.x+t.y<receiver.finish and t.z>receiver.start:collisions+=1
		for row:Dictionary in S.PEOPLE.data:
			if not S.school_open(ab) and row.category=="student" and S.at(row,ab+560).activity not in ["indoors","sleep"]:closed_classes+=1
			var plan:Array=S._plan(row,day)
			for event:Dictionary in plan:
				if event.begin<ab or event.end>ab+1440:continue
				var out:Dictionary=S.at(row,event.begin-1);var back:Dictionary=S.at(row,event.end)
				if out.activity!="journey" or back.activity!="journey" or not out.has("origin_site") or not back.has("destination_site"):bad_return+=1;continue
				if out.origin_site!=back.destination_site or out.destination_site!=back.origin_site or out.phase!="outbound" or back.phase!="return" or out.arrive_abs!=event.begin or back.depart_abs!=event.end:bad_return+=1
				routed[event.purpose]=int(routed.get(event.purpose,0))+1
				if event.purpose in ["errand","paperwork","shopping"]:
					if provisioned.has(row.address):bad_return+=1
					provisioned[row.address]=true
			if row.category not in ["adult","elder"]:continue
			var social:Dictionary=director.village._outing(row,day)
			if not social.is_empty():social_visits+=1
	check(cars.size()==100 and S.Drivers.DRIVERS.size()==10 and S.Drivers.SEATS.size()==4,"100 private owners and 10 drivers, max four passengers")
	check(done==2100 and collisions==0,"2100 facade trips with zero visitor/host car conflicts")
	check(bad_return==0 and routed.keys().size()>=6,"bounded trips return home; one provisioning adult per address")
	check(closed_classes==0,"no phantom weekend school shifts")
	print("PURPOSE_MATRIX elapsed_days=14 facade_round_trips=",done," private_conflicts=",collisions," school_weekend=",closed_classes," mismatched_return_or_duplicate=",bad_return," events=",routed," alternative_host_links=",longer," social_visits=",social_visits)
	# Stock Solo clock remains authoritative. Seek to Saturday then Monday at
	# the same school. Demand physical desks or walkers, not planned roster IDs.
	for check_day:int in [5,0]:
		var x:int=check_day*1440+530;var pos:Vector3=session.world.get_node("CivicDestinations/school").to_global(Vector3(-20.64,.095,-1.15))
		look_at_feet(pos)
		for f in 125:set_clock(x);await physics_frame
		var n:int=director.village_school.room.seated_count
		check(n==0 if check_day==5 else n>0,"actual village school weekend/weekday "+str([check_day,n]))
		print("PURPOSE_SOLO school_day=",check_day," drawn_chairs=",n)
	# Allow Panj map to stream once, then prove real local workers in native
	# physics. An en-route passenger cannot also staff that counter. Use an
	# afternoon shift for the pharmacy independent of the morning taxi roster.
	look_at_feet(session.world.panj.approach_origin);await frames(220)
	for row:Array in [["y_shop",577],["panj_pharmacy",889],["panj_bazaar",910],["panj_reception",1055]]:
		var key:String=row[0];if not director.landmarks.has(key):check(false,"missing "+key);continue
		look_at_feet(director.landmarks[key][0]+Vector3(-1.2,0,1.3));var grounded:={}
		for f in 180:
			set_clock(row[1]);await physics_frame
			if f%10:continue
			for id:String in director.walkers:
				var actor:CharacterBody3D=director.walkers[id]
				if actor.site==key and not actor.retiring and actor.is_on_floor() and actor.body_art and S.POSTS.has(id):grounded[id]=actor.activity
		check(not grounded.is_empty(),"present worker at "+key);print("PURPOSE_SOLO ",key," ",grounded)
	print("PURPOSE_SUMMARY scheduled=",done," host_conflicts=",collisions," returns_invalid=",bad_return," changed_hosts=",total_links)
	await finish()
