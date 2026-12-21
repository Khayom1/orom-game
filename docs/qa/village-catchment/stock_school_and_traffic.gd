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
	check(director.rows.size()==160,"159 registered residents plus explicitly distinct civilian desk role")
	check(director.landmarks.size()>=28,"20 authored home placements, eight registered village civic sites")
	var c:Node3D=director.village_school
	if not check(c.bound,"native shared school instantiated"):await finish();return
	var sc:Node3D=c.school
	look_at_feet(sc.to_global(Vector3(-10.25,.095,1.38)))
	var logic=director.village_motion
	var seen:={};var crossing_in:={};var crossing_out:={};var moved:={}
	var near_seen:={};var maximum_close:=0;var max_lift:=0.;var max_delta:=0.;var positions:={};var max_active:=0
	var rg:Node=session.world.get_node_or_null("PanjMarketTaxi/RegionalRoadTraffic")
	if not check(is_instance_valid(rg),"existing regional traffic shares the same world as the school"):await finish();return
	var peak:=0;var overlap:=0;var crossing_batches:=0
	var crossing_ids:={}
	var dismiss_only:bool="--dismissal-only" in OS.get_cmdline_user_args()
	for phase:int in 2:
		if dismiss_only and phase==0:continue
		var start:=414 if phase==0 else 719
		set_clock(start);await frames(40)
		for i in 33000:
			var m:int=start+mini(128,i/60)
			set_clock(m);await physics_frame
			var closen:=0
			peak=maxi(peak,rg.live.size())
			for rr:int in rg.live.keys():
				var car=rg.live[rr]
				if not is_instance_valid(car.body):continue
				for id:String in logic.trips:
					if logic.trips[id]!="crossing" or not director.walkers.has(id):continue
					var feet:Vector3=director.walkers[id].global_position
					var rel:Vector3=car.body.to_local(feet)
					crossing_ids[rr]=true
					crossing_batches+=1
					if absf(rel.x)<1.12 and absf(rel.z)<2.50 and absf(rel.y)<1.45:overlap+=1
			for id:String in logic.trips:
				if not director.walkers.has(id):continue
				var a:CharacterBody3D=director.walkers[id];var loc:Vector3=sc.to_local(a.global_position)
				if positions.has(id):
					var dif:Vector3=a.global_position-positions[id];max_delta=maxf(max_delta,Vector2(dif.x,dif.z).length());max_lift=maxf(max_lift,absf(dif.y))
				positions[id]=a.global_position;seen[id]=true
				if a.is_near:near_seen[id]=true;closen+=1
				if loc.x>-12.57 and loc.x< -12.18 and absf(loc.z)<.72 and a.current_clip=="walk":
					if phase==0:crossing_in[id]=true
					else:crossing_out[id]=true
				if c.room.seated.has(id):check(false,"identity duplicated "+id);await finish();return
				if a.distance_walked>3.:moved[id]=true
			for id:String in positions.keys():
				if not logic.trips.has(id):positions.erase(id)
			max_active=maxi(max_active,director.walkers.size());maximum_close=maxi(maximum_close,closen)
			if i%3600==0:print("STOCK_VILLAGE ",phase," tick=",i," in=",logic.handoffs_in," out=",logic.handoffs_out," seats=",c.room.seated_count," bodies=",director.walkers.keys())
			if phase==1 and i>3600 and i%3600==0:
				for id:String in logic.trips:
					if not director.walkers.has(id):continue
					var actor:CharacterBody3D=director.walkers[id]
					print("VILLAGE_STOCK_CONTACT ",id," ",logic.trips[id]," local=",sc.to_local(actor.global_position)," next=",sc.to_local(actor.road[actor.foot_index])," goal=",actor.guided_arrived," blocked=",actor.blocked_ticks)
			if (phase==0 and logic.handoffs_in==21 and c.room.seated_count==21) or (phase==1 and logic.handoffs_out==21 and logic.crossed==21 and c.room.seated_count==0):break
		for id:String in logic.trips:
			if not director.walkers.has(id):continue
			var a:CharacterBody3D=director.walkers[id]
			print("STOCK_PORT ",id,"=",logic.trips[id]," pos=",sc.to_local(a.global_position)," dest=",sc.to_local(a.road[a.foot_index])," blocked=",a.blocked_ticks)
		check((c.room.seated_count==21 and crossing_in.size()==21) if phase==0 else (c.room.seated_count==0 and crossing_out.size()==21 and logic.crossed==21),"all 21 complete native transit phase "+str(phase))
		positions.clear()
	check(seen.size()==21 and moved.size()==21 and max_active<=director.WALKERS and max_delta<.15 and max_lift<.44,"21 unique native walkers, stream budget and continuous position")
	check(near_seen.size()>0 and maximum_close<=2,"two-rig limit for watched pupils")
	check(overlap==0,"observed live regional hulls do not intersect a crossing pupil")
	print("STOCK_SHARED_TRAFFIC peak=",peak," unique_during_crossings=",crossing_ids.keys()," observations=",crossing_batches," overlap=",overlap," curb_holds=",logic.verge.held," sampled=",logic.verge.samples)
	print("VILLAGE_STOCK_ROUTES articulated=",near_seen.size()," maxnear=",maximum_close," crossed_RB08=",logic.crossed," bothdirs IDs=",seen.size()," distinct, threshold in/out ",crossing_in.size(),"/",crossing_out.size()," cap=",max_active," max_delta=",max_delta," vertical=",max_lift)
	await finish()
