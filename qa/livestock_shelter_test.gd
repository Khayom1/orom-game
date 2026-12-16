extends SceneTree
const Main=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Anchors=preload("res://game/rural_anchors.gd")
const Pen=preload("res://game/livestock_shelter.gd")
const SURVEYED:=[Vector2(-299,817),Vector2(-291,841)]
var survey_rows:Array[Dictionary]=[]
const BAYS38:=[Vector2(-242,756),Vector2(-227,754),Vector2(-262,841),Vector2(-267,759)]
const INFILL40:=[Rect2(-287,792,18,16),Rect2(-231,792,18,16)]
var game:Node3D
var pen:Node3D
var checks:Array[Dictionary]=[]
var authority:=true
var transfers:=0
var feet_ground:=0
const STICK:=0

func _initialize()->void:run.call_deferred()

func check(name:String,value:bool,detail:Variant=null)->void:
	checks.append({"check":name,"passed":value,"detail":detail})
	print(("PASS " if value else "FAIL ")+name+" "+str(detail))

func frames(n:int)->void:
	for i in n:await physics_frame

func _press(id:int,at:Vector2,down:bool)->void:
	var e:=InputEventScreenTouch.new();e.index=id;e.position=at;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func _walk(to:Vector3)->bool:
	var rest:Vector2=game.controls.stick_rest()
	_press(STICK,rest,true)
	var e:=InputEventScreenDrag.new()
	e.index=STICK
	e.position=rest+Vector2.UP*(game.controls.STICK_RADIUS*game.controls.control_scale()*.66)
	e.relative=e.position-rest
	Input.parse_input_event(e);Input.flush_buffered_events()
	var reached:=false
	for tick in 235:
		var delta:Vector3=to-game.player.global_position;delta.y=0
		if delta.length()<.26:reached=true;break
		game.player.yaw=atan2(-delta.x,-delta.z)
		await physics_frame
		if game.player.is_on_floor() and game.world_stream.is_ground_ready(game.player.global_position):
			feet_ground+=1
	_press(STICK,rest,false)
	await frames(7)
	return reached and game.player.is_on_floor()

func _aim(target:Node3D)->void:
	game.player.first_person=true
	await frames(8)
	for i in 2:
		var d:Vector3=target.interaction_point()-game.camera.global_position
		game.player.yaw=atan2(-d.x,-d.z)
		game.player.pitch=atan2(d.y,Vector2(d.x,d.z).length())
		await frames(7)
	game.interaction.refresh_context()

func _use(target:Node3D,action:StringName)->bool:
	await _aim(target)
	if game.interaction.target!=target or game.interaction.action!=action:return false
	var at:Vector2=game.controls.action_centers()[&"context"]
	_press(1,at,true);_press(1,at,false)
	await frames(3)
	return true

func _hit(a:Vector3,b:Vector3,mask:int)->Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

func _source_clearance(site:Dictionary,plot:Rect2)->bool:
	if not Rect2(site.region).encloses(plot.grow(.5)):return false
	for parcel in INFILL40:
		if plot.grow(4.0).intersects(parcel):return false
	for at in BAYS38:
		if plot.grow(8.0).has_point(at):return false
	var nav:Dictionary=Anchors.describe(site)
	for id:String in nav.nodes:
		var a:Vector3=nav.nodes[id]
		if plot.grow(1.5).has_point(Vector2(a.x,a.z)):return false
		for other:String in nav.edges[id]:
			if id>other:continue
			var b:Vector3=nav.nodes[other]
			var n:=maxi(1,ceili(a.distance_to(b)/.4))
			for i in range(1,n):
				var p:=a.lerp(b,float(i)/n)
				if plot.grow(1.5).has_point(Vector2(p.x,p.z)):return false
	return true

func _site()->Dictionary:
	for row in Rural.VILLAGES:
		if row.id==Pen.SITE_ID:return row
	return {}

func _survey(site:Dictionary,xz:Vector2)->Dictionary:
	var at:=Vector3(xz.x,Rural.height(xz.x,xz.y),xz.y)
	var plot:=Rect2(xz-Pen.SIZE*.5,Pen.SIZE)
	var room:=_source_clearance(site,plot)
	var terrain_ok:=true
	var min_y:=INF
	var max_y:=-INF
	var highest:=""
	for x in 7:
		for z in 9:
			var p:=Vector3(lerpf(plot.position.x,plot.end.x,float(x)/6),at.y,lerpf(at.z-5.15,plot.end.y,float(z)/8))
			var hit:=_hit(p+Vector3.UP*4,p-Vector3.UP*4,1|16)
			if hit.is_empty() or not game.world_stream.is_ground_ready(p) or is_finite(Rural.water_height(p.x,p.z)):
				terrain_ok=false
				continue
			min_y=minf(min_y,hit.position.y)
			if hit.position.y>max_y:
				max_y=hit.position.y
				highest=str(hit.collider.get_path())
	var blockers:Array[String]=[]
	for span in [[Vector3(Pen.SIZE.x,2.10,Pen.SIZE.y),Vector3(0,1.34,0)],
		[Vector3(2.3,1.93,2.45),Vector3(0,1.28,-4.28)]]:
		var vol:=BoxShape3D.new();vol.size=span[0]
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=vol
		query.transform=Transform3D(Basis.IDENTITY,at+(span[1] as Vector3))
		query.collision_mask=1|4|8|16
		for hit:Dictionary in game.get_world_3d().direct_space_state.intersect_shape(query,5):
			blockers.append(str(hit.collider.get_path()))
	var good:=room and terrain_ok and blockers.is_empty() and max_y-min_y<=.24 and max_y<=at.y+.21
	return {"xz":xz,"at":at,"source_clearance":room,"ground":terrain_ok,"min_y":min_y,"max_y":max_y,"highest_hit":highest,"blockers":blockers,"passed":good}

func run()->void:
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	Engine.max_fps=0
	game.frame_sampling_active=false
	game.player.set_physics_process(false)
	game.player.enabled=false
	var site:=_site()
	var xz:Vector2=SURVEYED[0]
	var a:=Vector3(xz.x,Rural.height(xz.x,xz.y),xz.y)
	game.player.global_position=a+Vector3(0,.15,-5.15)
	game.player.reset_motion()
	game._update_rural_observers()
	var village:Node3D
	for i in 780:
		await physics_frame
		village=game.rural_world.sites.get(Pen.SITE_ID)
		if village!=null and game.world_stream.is_area_ready(a,42) and game.rural_world._decor.has(Vector2i(-5,12)) and game.rural_world._decor.has(Vector2i(-5,13)):break
	check("actual Bogiston settlement, family profile and local terrain streamed",village!=null and game.world_stream.is_area_ready(a,11))
	if village==null:await done();return
	var home:Dictionary={}
	for row:Dictionary in village.homes:
		if row.id==Pen.HOME_ID:home=row.duplicate(true);break
	home["site"]=Pen.SITE_ID
	var aziz:Dictionary=game.rural_life.records.get("bog_aziz",{})
	var madina:Dictionary=game.rural_life.records.get("bog_madina",{})
	check("existing home has exact Aziz/Madina family record, not a new household",
		home.get("household")==Pen.HOUSEHOLD_ID and aziz.get("home")==Pen.HOME_ID and madina.get("home")==Pen.HOME_ID
		and aziz.get("family")==Pen.HOUSEHOLD_ID and madina.get("family")==Pen.HOUSEHOLD_ID)
	check("all proposed survey boxes avoid old home/NPC routes, exact #40 plots and #38 mapped bay margins",
		SURVEYED.all(func(center):return _source_clearance(site,Rect2(center-Pen.SIZE*.5,Pen.SIZE))))
	var selection:Dictionary={}
	for center in SURVEYED:
		var info:=_survey(site,center)
		survey_rows.append(info)
		if selection.is_empty() and info.passed:selection=info
	check("refuse the original blocked site; use only a real dry, supported, unobstructed alternate",
		not survey_rows[0].passed and not selection.is_empty(),{"survey":survey_rows,"selected":selection.get("xz")})
	if selection.is_empty() or home.get("household")!=Pen.HOUSEHOLD_ID:
		await done();return
	if "--place-reviewed-pilot" not in OS.get_cmdline_user_args():
		await done();return
	a=selection.at
	game.player.global_position=a+Vector3(0,.15,-5.15)
	game.player.reset_motion()
	var goats_before:Dictionary=game.rural_fauna.capture_state()
	var rural_before:Dictionary=game.rural_life.capture_state()
	pen=Pen.new()
	game.add_child(pen)
	var wrong:=home.duplicate();wrong["household"]="household_p021"
	check("wrong family cannot construct somebody else's pilot shelter",not pen.build(wrong,a,game.player,func():return authority))
	var built:bool=pen.build(home,a,game.player,func():return authority)
	check("bounded pen builds with reuse of existing household only; native herd and global saves untouched",
		built and not pen.build(home,a,game.player,func():return authority) and goats_before==game.rural_fauna.capture_state()
		and rural_before==game.rural_life.capture_state())
	if not built:await done();return
	game.interaction.performed.connect(func(kind:StringName,target:Node3D):
		if target in pen.stations and kind in Pen.LABELS:transfers+=1)
	game.player.enabled=true
	game.player.first_person=true
	game.player.set_physics_process(true)
	await frames(24)
	var front:=a+Vector3(0,1.1,-4.7)
	var rear:=a+Vector3(0,1.1,-2.4)
	var blocked:=_hit(front,rear,16)
	check("closed gate's actual moving leaf blocks passage",not blocked.is_empty() and blocked.collider==pen.gate.leaf)
	var opened:=await _use(pen.gate,&"door_open")
	await frames(40)
	check("ordinary context opens the real gate and removes its centre collision",
		opened and pen.gate.fraction>.94 and _hit(front,rear,16).is_empty())
	var walk:=await _walk(a+Vector3(0,0,-.34))
	check("actual touch movement enters from outside on supported ground without jump or teleport",
		walk and feet_ground>40 and game.player.jump_count==0 and not game.player.in_water,feet_ground)
	var s:Dictionary=pen.capture_state()
	var before_feed:=transfers
	var feed:=await _use(pen.stations[0],Pen.LABELS[0])
	var fed:Dictionary=pen.capture_state()
	check("ordinary signed feed station transfers one finite reserve unit into its actual trough",
		feed and transfers==before_feed+1 and fed.feed_stock==s.feed_stock-1 and fed.feed_trough==1 and pen._floors[0].visible)
	var water:=await _use(pen.stations[1],Pen.LABELS[1])
	var watered:Dictionary=pen.capture_state()
	check("ordinary water station fills displayed water independently without inventing stock",
		water and transfers==before_feed+2 and watered.water_stock==s.water_stock-1 and watered.water_trough==1 and watered.feed_trough==1 and pen._floors[1].visible)
	for i in 3:await _use(pen.stations[0],Pen.LABELS[0])
	var capped:Dictionary=pen.capture_state()
	check("full trough holds its checked capacity, repeated context uses consume nothing else",
		capped.feed_trough==Pen.FEED_BIN and capped.feed_stock==Pen.FEED_STOCK-Pen.FEED_BIN and
		pen.stations[0].action_for(game.player)==&"" and not pen.stations[0].use(game.player,Pen.LABELS[0]))
	var bad:=capped.duplicate()
	bad["pen"]="other_pen"
	var untrusted:=CharacterBody3D.new()
	var safe:bool=not pen.read_pilot_state(bad) and not pen.stations[1].use(untrusted,Pen.LABELS[1])
	bad=capped.duplicate()
	bad["water_stock"]=Pen.WATER_STOCK
	safe=safe and not pen.read_pilot_state(bad) and pen.capture_state()==capped
	untrusted.free()
	authority=false
	safe=safe and pen.stations[1].action_for(game.player)==&"" and not pen.read_pilot_state(s) and pen.capture_state()==capped
	authority=true
	check("invalid identity, budget and actor, or no authority all fail without state mutation",safe)
	check("bounded typed pilot state restores retained quantities without a new game file",
		pen.read_pilot_state(s) and pen.capture_state()==s and not pen._floors[0].visible and not pen._floors[1].visible)
	var roof:=_hit(a+Vector3(0,5,1.8),a+Vector3(0,.4,1.8),1)
	var visual:Array[Node]=pen.find_children("*","MeshInstance3D",true,false)
	var tris:=0
	for node:MeshInstance3D in visual:
		tris+=node.mesh.get_faces().size()/3
	check("roof blocks a real ray above standing clearance and assembly costs remain bounded",
		not roof.is_empty() and pen.is_ancestor_of(roof.collider) and roof.position.y-a.y>2.3
		and visual.size()<=5 and tris>220 and tris<3000,
		{"mesh_nodes":visual.size(),"triangles":tris,"shapes":pen.find_children("*","CollisionShape3D",true,false).size(),"active_animals":0})
	await done()

func done()->void:
	var passed:=checks.all(func(row):return row.passed)
	var f:=FileAccess.open("res://build/livestock-shelter-test.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed":passed,"checks":checks,"site_survey":survey_rows,"engine":Engine.get_version_info().string,
		"scope":"Actual streamed Main/physics/touch fixture, empty shelter and isolated finite stocks only; no real animal spawn/world save."},"\t"))
	f.close()
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	game.queue_free()
	await frames(12)
	print("OROM_LIVESTOCK_SHELTER_"+("OK" if passed else "FAIL")+" checks="+str(checks.size()))
	quit(0 if passed else 1)
