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
			check(m.site=="" and m.activity=="study_elsewhere","Panj-only calendar does not duplicate village enrollment "+p.id);later+=1
	check(am.size()==24 and pm.size()==24 and later==21,"24+24 Panj and 21 distinct village recipients")
	for id:String in am:check(not pm.has(id),"pupil no double shift "+id)
	set_clock(484)
	look_at_feet(session.world.panj.approach_origin)
	for i in 550:
		await physics_frame;if is_instance_valid(director.classroom):break
	if not check(is_instance_valid(director.classroom),"Panj school actually streamed"):await finish();return
	var room:Node3D=director.classroom
	look_at_feet(room.school.to_global(Vector3(0,0,2.5)));await frames(155)
	check(room.seated_count==24,"rendered all 24 morning pupils, actual="+str(room.seated_count))
	check(room.batches.size()<=6,"batched seats not 24 animated skins")
	var report:Dictionary=director.sample_state();var seen:=PackedVector3Array()
	for id:String in room.seated:
		var pos:Vector3=room.point(room.seated[id]);var ok:=true
		for other:Vector3 in seen:
			if pos.distance_to(other)<.48:ok=false
		check(ok and room.school.under_roof(pos) and not report.residents.has(id),"unique indoor seat "+id);seen.append(pos)
	print("PEOPLE_AM seats=",room.seated_count," batches=",room.batches.size()," active=",director.walkers.size())
	set_clock(765);await frames(85)
	check(room.seated_count==24,"rendered all 24 afternoon pupils");check(room.seated.keys().all(func(id:String)->bool:return pm.has(id)),"afternoon identity change")
	var school_key:="";var has_teacher:=false
	for id:String in director.walkers:
		if director.rows[id].role=="teaching" and director.walkers[id].activity=="teach":has_teacher=true;school_key=id;break
	check(has_teacher,"real teacher working near school")
	if has_teacher:
		var a:CharacterBody3D=director.walkers[school_key];var start:=a.global_position;var own:=a.get_instance_id();var traveled:float=a.distance_walked
		await frames(480)
		print("PEOPLE_ON_DUTY id=",school_key," role=",a.activity if is_instance_valid(a) else "dropped"," route=",a.road if is_instance_valid(a) else []," walked=",a.distance_walked-traveled if is_instance_valid(a) else 0)
		check(is_instance_valid(a) and a.get_instance_id()==own and a.is_on_floor() and a.distance_walked>traveled+.2,"same teacher has real movement and ground, moved "+str(a.distance_walked-traveled))
		check(a.body_art!=null and a.mesh.skin!=null and a.anim.has_animation("walk"),"native teacher authored skinned mesh and gait")
	look_at_feet(director.landmarks.panj_reception[0]+Vector3.BACK*1.4);set_clock(566);await frames(180)
	check(director.walkers.has("panj_public_desk"),"civilian reception staffed")
	look_at_feet(director.landmarks.y_clinic[0]+Vector3.BACK*1.4);set_clock(574);await frames(230)
	check(director.walkers.size()<=director.WALKERS,"walker cap")
	var staff:=""
	for id:String in director.walkers:
		if director.walkers[id].site=="y_clinic":staff=id;break
	check(not staff.is_empty(),"existing medical roster at village clinic")
	if not staff.is_empty():
		var a:CharacterBody3D=director.walkers[staff];var pf:Vector3=a.global_position
		look_at_feet(pf+Vector3.BACK*1.2);await frames(32)
		var nearest:String=director.speech._nearest(2.35,true)
		check(not nearest.is_empty(),"supported nearby conversation")
		if nearest!="":
			director.speech._speak(nearest,true)
			check(director.speech.caption.visible and director.speech.last_line.length()>12,"named Tajik spoken caption")
			check(director.speech.audio.stream!=null,"real matching offline Tajik voice loaded")
	look_at_feet(director.landmarks.home_121[0]+Vector3.BACK*3.0);set_clock(1160);await frames(210)
	var household:=0
	for id:String in director.walkers:
		if director.walkers[id].person.address==121:household+=1
	check(household>=1,"canonical original family visible at their own real home")
	check(not director.walkers.has("farhod"),"no second Farhod")
	look_at_feet(Vector3(635,0,630));await frames(95)
	check(director.walkers.is_empty() and room.seated_count==0,"distant district releases crowd bodies and batches")
	await finish()
