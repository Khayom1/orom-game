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
	var ids:Dictionary={};var seats:Dictionary={};var home_hits:Dictionary={};var services:Dictionary={};var frames_walked:=0
	var snapshots:=[]
	for house in range(121,141):
		var tag:="home_%d"%house;look_at_feet(director.landmarks[tag][0]+Vector3.BACK*1.8)
		for i in 162:
			set_clock(1160)
			await physics_frame
		var household:=0
		for id:String in director.walkers:
			var a:CharacterBody3D=director.walkers[id]
			if not is_instance_valid(a.body_art) or not is_instance_valid(a.mesh) or a.mesh.skin==null:continue
			if a.person.address==house and a.is_on_floor():household+=1;ids[id]=true
			if a.distance_walked>.10:frames_walked+=1
		home_hits[house]=household
		check(household==0,"off-duty household is inside after closing "+str(house))
	for plan:Array in [["y_clinic",574],["y_shop",575],["y_school",577],["panj_school",482],["panj_school",768],["panj_hospital",542],["panj_hospital",1265],["panj_reception",574],["panj_bazaar",600],["panj_shop",590],["panj_reception",1041],["panj_pharmacy",550],["panj_hospital",632]]:
		var site:String=plan[0];var m:int=plan[1]
		if site.begins_with("panj_") and not director.landmarks.has(site):
			look_at_feet(session.world.panj.approach_origin);await frames(270)
		if not director.landmarks.has(site):continue
		var gate:Vector3=director.landmarks[site][0]
		if site.begins_with("panj_"):
			var key:="public_reception" if site=="panj_reception" else site.trim_prefix("panj_")
			var building:Node3D=session.world.panj.art[key]
			gate=building.to_global(Vector3(0,.2,1.21 if site!="panj_bazaar" else 5.55))
		look_at_feet(gate+Vector3.RIGHT*.75)
		for i in 195:
			set_clock(m)
			await physics_frame
		var local:Array=[]
		for id:String in director.walkers:
			var a:CharacterBody3D=director.walkers[id]
			if a.site==site and is_instance_valid(a.body_art) and a.is_on_floor():ids[id]=true;local.append([id,a.activity]);services[id]=true
		if site=="panj_school":
			for id:String in director.classroom.seated:seats[id]=true;ids[id]=true
		snapshots.append([site,m,local])
		check(local.size()>0,"a grounded worker or visitor at "+site+" "+str(m))
	print("PEOPLE_CENSUS homes=",JSON.stringify(home_hits)," actual_distinct=",ids.size()," rendered_students=",seats.size()," service_walkers=",services.size()," samples_moved=",frames_walked)
	print("PEOPLE_SITES ",JSON.stringify(snapshots))
	check(seats.size()==48,"both real school groups in this run; unique rendered seats")
	check(ids.size()>=55,"both physical school cohorts and at least seven distinct working adults actually observed")
	await finish()
