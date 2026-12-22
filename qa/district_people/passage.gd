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
	var all:Dictionary={};var am:Dictionary={};var pm:Dictionary={};var later:=0
	for p:Dictionary in S.PEOPLE.data:
		check(not all.has(p.id) and String(p.name).length()>0,"unique named person "+p.id);all[p.id]=true
		var m:=S.at(p,484);var a:=S.at(p,765)
		if m.activity=="class":am[p.id]=m.lane
		if a.activity=="class":pm[p.id]=a.lane
		if p.category=="student" and p.school!=S.PANJ_SCHOOL:
			check(m.site=="" and m.activity=="study_elsewhere","unbuilt village school never fabricated "+p.id);later+=1
	check(am.size()==24 and pm.size()==24 and later==21,"24+24 Panj and 21 separate village")
	for id:String in am:check(not pm.has(id),"pupil no double shift "+id)
	set_clock(501)
	look_at_feet(session.world.panj.approach_origin)
	for i in 500:
		market.clock.elapsed=501.-476.
		await physics_frame
		if director.classroom:break
	var room:Node3D=director.classroom
	look_at_feet(room.school.to_global(Vector3(.72,.14,2.8)))
	for i in 80:
		market.clock.elapsed=501.-476.;await physics_frame
	check(room.seated_count==24,"class occupied ahead of bell")
	var slots:Dictionary=room.seated.duplicate();var ids:Dictionary={};var before:=Vector3.ZERO;var selected:="";var max_tick:=0.;var clips:Dictionary={};var min_z:=INF;var max_z:=-INF
	for i in range(1300):
		# Advance continuously into recess (not a discontinuous clock seek).
		market.clock.elapsed=minf(505.,501.+float(i)/60.)-476.
		await physics_frame
		if selected.is_empty() and not director.passage.trip.is_empty():
			selected=director.passage.trip.keys()[0]
			check(slots.has(selected),"walk owner was previously seated")
		if not selected.is_empty() and director.walkers.has(selected):
			var a:CharacterBody3D=director.walkers[selected]
			var at:Vector3=a.global_position;var local:Vector3=room.school.to_local(at)
			min_z=minf(min_z,local.z);max_z=maxf(max_z,local.z)
			if before!=Vector3.ZERO:max_tick=maxf(max_tick,before.distance_to(at))
			before=at;clips[a.current_clip]=true
			if i%50==0:check(not room.seated.has(selected),"seat released while body owns it")
		if director.passage.completed_out>0:break
	print("SCHOOL_OUT trip=",selected," traversed_from_z=",min_z," to_z=",max_z," max_tick=",max_tick," out=",director.passage.completed_out," queued=",director.passage.queued.size()," bodies=",director.walkers.keys())
	check(director.passage.completed_out>0 and min_z<3.7 and max_z>6.65 and max_tick<.15 and clips.has("walk"),"seat to yard over real doorway without a teleport")
	# Move time continuously to next lesson. Keep observing, no actor moved here.
	for i in range(3800):
		market.clock.elapsed=minf(516.,505.+float(i)/60.)-476.
		await physics_frame
		if director.passage.completed_in>0:break
	print("SCHOOL_IN returned=",director.passage.completed_in," retained seats=",room.seated_count," closeups=",room.near_seats.size()," trip=",director.passage.trip)
	check(director.passage.completed_in>0,"pupil returned through real door to a chair")
	var occupied:Dictionary={};for id:String in room.seated:occupied[room.seated[id]]=true
	check(occupied.size()==room.seated_count and room.seated_count<=24,"one pupil per physical seat")
	await finish()
