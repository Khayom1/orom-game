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
	var v:RefCounted=director.village
	await frames(45)
	check(v.initialized and not v.neighbors.is_empty(),"known households have real neighbor gates")
	var m:=540
	set_clock(m);await frames(38)
	var valid:=true
	for id:String in director.duties:
		var duty:Dictionary=director.duties[id]
		if duty.site.begins_with("work_orchard_") or duty.site.begins_with("work_vines_"):valid=false
	check(valid,"trees and trellises do not manufacture unauthorized extra jobs")
	var seen:Dictionary={};var near_count:=0
	for t in range(954,1026):
		for p:Dictionary in director.rows.values():
			var w:Dictionary=v.plan(p,S.at(p,t),t)
			if w.activity in ["neighbor_visit","community_visit"]:
				seen[w.activity]=[t,w.site,p.id]
	for kind:String in seen:
		var x:Array=seen[kind];m=int(x[0]);var site:String=x[1]
		look_at_feet(director.landmarks[site][0]+Vector3(1.45,0,1.25))
		for i in 240:set_clock(m);await physics_frame
		for id:String in director.walkers:
			var a:CharacterBody3D=director.walkers[id]
			if a.site==site and a.activity==kind and a.body_art!=null and a.is_on_floor():near_count+=1;break
	check(seen.has("neighbor_visit") and seen.has("community_visit") and near_count==2,"both authored social visits appear naturally")
	print("VILLAGE_WORKDAY neighbor_visits=",near_count," social=",seen)
	await finish()
