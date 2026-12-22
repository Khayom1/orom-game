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
	var homes:RefCounted=director.home_life
	var have:Dictionary={};var ids:Dictionary={};var counts:Dictionary={}
	for h:Dictionary in homes.all_sites():
		have[h.id]=true;ids[h.resident_id]=true;counts[h.zone]=int(counts.get(h.zone,0))+1
	check(have.size()==homes.all_sites().size() and ids.size()==have.size(),"unique real facade, unique game resident")
	check(have.size()==300 and counts.size()==3,"300 linked homes across all three gameplay regions: "+str(counts))
	for h:Dictionary in homes.all_sites():
		if not have.has(h.neighbor) or h.neighbor==h.id or h.path.size()<2:check(false,"bad visit link "+str(h.id))
	print("FACADE address=",have.size()," sample=",homes.all_sites()[0])
	var cam:=Camera3D.new();root.add_child(cam);cam.make_current()
	# Physically enter normal scene, then use QA observer/clock seek. Actual
	# residents must complete the trip with normal CharacterBody3D physics.
	var tested:={};var sorted:Array=homes.all_sites().duplicate();var attempts:={}
	sorted.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(homes.legs[a.id])<float(homes.legs[b.id]))
	for h:Dictionary in sorted:
		if tested.has(h.zone) or int(attempts.get(h.zone,0))>=7:continue
		if float(homes.legs[h.id])>70.:continue
		var day:int=int(h.visit_day)*1440
		var t:Vector3i=homes.timing(h,day+500)
		var neighbor:Dictionary=homes.homes[h.neighbor]
		var start:Vector3=homes._v(neighbor.path[0]);var door:Vector3=homes._v(h.path[0])
		var screen:Vector3=homes._v(h.screen)
		var dir:Vector3=(screen-door).normalized()
		var pos:Vector3=door+dir*4.
		if pos.distance_to(start)>34.:continue
		attempts[h.zone]=int(attempts.get(h.zone,0))+1
		look_at_feet(pos);await frames(40)
		cam.global_position=director.player.global_position+Vector3.UP*1.55
		cam.look_at(cam.global_position+(Vector3(start.x,cam.global_position.y,start.z)-cam.global_position).normalized()*-4.)
		set_clock(day+t.z)
		await frames(45)
		var id:String=h.resident_id
		if not director.walkers.has(id):
			print("FACADE skip ",id," screens=",homes.screens.has(h.id)," seen=",homes._seen(director,director.foot(start)) if director.foot(start).is_finite() else true);continue
		var a:CharacterBody3D=director.walkers[id];var fs:=a.global_position;var inst:=a.get_instance_id()
		# Look at the arriving neighbor from the front of the real screened entrance.
		cam.look_at(Vector3(door.x,cam.global_position.y-.35,door.z))
		var before:int=homes.hidden_entries
		var longest:=0.;var was_ground:=false;var reached:=false;var reason:=""
		print("FACADE tracking ",h.zone," ",id," start=",fs," route=",a.road.size())
		for f in ceili((float(homes.legs[h.id])/.75+8)*60.):
			await physics_frame
			if not director.walkers.has(id):break
			var b:CharacterBody3D=director.walkers[id]
			if b.get_instance_id()!=inst:reason="identity swap";break
			was_ground=was_ground or b.is_on_floor();longest=maxf(longest,b.distance_walked)
			reached=reached or b.guided_arrived
			if b.blocked_ticks>12:break
			if f>60 and f%30==0 and b.guided_arrived:
				cam.look_at(cam.global_position+Vector3.UP*.2+dir*4.)
		if homes.hidden_entries>before and longest>2 and was_ground and not homes.blocked.has(id):
			print("FACADE PASS zone=",h.zone," door=",h.id," walked_m=",longest," same_body=",inst," occluded=",not homes._seen(director,director.foot(door)))
			tested[h.zone]=id
			check(true,"same "+h.zone+" actor completed physical house return, walked="+str(longest)+" identity="+id)
			check(not director.walkers.has(id) and not homes.live.has(id),"inside is virtual, no body")
		else:print("FACADE TRY ",id," gap=",start.distance_to(door)," walked=",longest," grounded=",was_ground," reached=",reached," blocked=",homes.blocked.has(id))
		for rid:String in homes.live.keys():director._remove(rid)
		if tested.size()==3:break
	check(tested.size()==3,"all three regions demonstrated native home arrival "+str(tested))
	check(director.walkers.size()<=director.WALKERS and homes.live.size()<=homes.MAX_ACTIVE,"native foreground limits")
	cam.queue_free();await finish()
