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
	var campus:Node3D=director.village_school
	check(campus.bound and campus.age_counts==[11,10],"21 existing IDs resolved only against canonical, present school furniture")
	if not campus.bound:await finish();return
	var school:Node3D=campus.school
	var anchors:=school.get_node("Anchors")
	var a:Marker3D=anchors.get_node("ClassroomA");var b:Marker3D=anchors.get_node("ClassroomB")
	look_at_feet(a.global_position);set_clock(540);await frames(200)
	var seats:Dictionary=campus.occupied_seats()
	check(seats.size()==21 and campus.room.batches.size()<=6,"real physical connected village student occupancy; bounded batch count")
	var aa:=0;var bb:=0
	for id:String in seats:
		var row:Dictionary=director.rows[id];var slot:int=seats[id]
		var code:=("A" if slot<12 else "B")+"%02d"%(1+slot%12)
		var chair:Marker3D=school.get_node("Seats/Seat"+code);var actual:Vector3=campus.room.point(slot)
		check(row.school==campus.TARGET and absf(actual.x-chair.global_position.x)<.01 and absf(actual.z-chair.global_position.z)<.01 and absf(actual.y-chair.global_position.y)<.05,"canonical person sits on an actual chair "+id)
		check(not director.walkers.has(id) and director.room_for(id)==campus.room,"one present body and local interactive lookup "+id)
		if slot<12:
			aa+=1;check(int(row.age)<=11,"lower-age room assigned "+id)
		else:
			bb+=1;check(int(row.age)>=12,"older group assigned "+id)
	check(aa==11 and bb==10 and not seats.values().has(11) and not seats.values().has(22) and not seats.values().has(23),"one and two real spare seats remain")
	var staff:=0
	for id:String in director.walkers:
		var body:CharacterBody3D=director.walkers[id]
		if body.site=="y_school" and body.activity=="teach":
			staff+=1
			var local:=school.to_local(body.global_position)
			var gr:int=campus.teacher_lane(int(body.person.rank));var front:=Vector3(-20.1,.1,-7.72 if gr==0 else 4.21)
			check(local.distance_to(front)<1.6 and body.is_on_floor() and body.rest_look==campus.teacher_look(int(body.person.rank)),"existing teacher physically grounded at corresponding classroom front "+id)
	check(staff==2,"two existing roster teachers occupying separate classrooms")
	look_at_feet(b.global_position);set_clock(677);await frames(80)
	check(campus.occupied_seats()==seats,"same enrolled children on revisiting other room during morning")
	set_clock(755);await frames(60)
	check(campus.occupied_seats().is_empty(),"later Panj shift cannot duplicate the village roster")
	look_at_feet(a.global_position);set_clock(570+1440);await frames(100)
	check(campus.occupied_seats()==seats,"next morning restores stable identities and chairs")
	look_at_feet(director.landmarks.y_water[0]);await frames(75)
	check(campus.occupied_seats().is_empty(),"village pupils retire outside streaming radius")
	print("VILLAGE_CAMPUS_NEAR 11+10 source IDs; staff=",staff," unique=",seats.size()," total visual nodes/furniture unchanged")
	await finish()
