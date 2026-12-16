extends SceneTree
## Native footprint only. Intentionally never instantiates a stock prototype,
## barn, station or animal, and never mutates world, household, or save state.
const Main=preload("res://game/main.tscn")
const Rural=preload("res://game/rural_layout.gd")
const Anchors=preload("res://game/rural_anchors.gd")
const SITE_ID:="bogiston"
const FAMILY:="bog_family_01"
const HOME:="bog_home_01"
const YARD:=Rect2(-295,756.2,8,6)
const STALL:=Rect2(-293,753.2,4,3)
const ACCESS:=Rect2(-291.9,750.8,1.8,5.4)
const BAYS38:=[Vector2(-242,756),Vector2(-227,754),Vector2(-262,841),Vector2(-267,759)]
const INFILL40:=[Rect2(-287,792,18,16),Rect2(-231,792,18,16)]
const P023_RESERVED:=[Rect2(-297.5,838.9,7,8.2),Rect2(-285.5,839.95,14.25,8.05),
	Rect2(-271.25,845.5,21.55,1.6),Rect2(-270.25,837.9,1.2,8.6),Rect2(-294.5,837.9,24.85,1.35)]
var game:Node3D
var checks:Array[Dictionary]=[]
var rows:Dictionary={}

func _initialize()->void:run.call_deferred()

func check(label:String,passed:bool,detail:Variant=null)->void:
	checks.append({"label":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func _point(p:Vector2)->Vector3:
	return Vector3(p.x,Rural.height(p.x,p.y),p.y)

func _section(rect:Rect2)->Dictionary:
	var min_y:=INF
	var max_y:=-INF
	var highest:=""
	var ready:=true
	var dry:=true
	var count:=0
	var physics:=game.get_world_3d().direct_space_state
	var probe:=rect.grow(.15)
	for x in range(ceili(probe.size.x/.40)+1):
		for z in range(ceili(probe.size.y/.40)+1):
			var xy:=probe.position+Vector2(minf(float(x)*.40,probe.size.x),minf(float(z)*.40,probe.size.y))
			var p:=_point(xy)
			var hit:=physics.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*3,p-Vector3.UP*3,1|16))
			ready=ready and game.world_stream.is_ground_ready(p) and not hit.is_empty()
			dry=dry and not is_finite(Rural.water_height(p.x,p.z))
			if hit.is_empty():continue
			count+=1
			min_y=minf(min_y,hit.position.y)
			if hit.position.y>max_y:
				max_y=hit.position.y
				highest=str(hit.collider.get_path())
	var shape:=BoxShape3D.new()
	shape.size=Vector3(probe.size.x,2.15,probe.size.y)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.transform=Transform3D(Basis.IDENTITY,_point(rect.get_center())+Vector3.UP*1.35)
	query.collision_mask=1|4|8|16
	var blockers:Array[String]=[]
	for hit:Dictionary in physics.intersect_shape(query,6):
		blockers.append(str(hit.collider.get_path()))
	return {"xz":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],
		"probes":count,"ready":ready,"dry":dry,"min_y":min_y,"max_y":max_y,"highest":highest,
		"blockers":blockers,"ok":ready and dry and count>30 and not highest.is_empty() and blockers.is_empty() and max_y-min_y<=.24}

func _away_from_original(site:Dictionary,hull:Rect2)->bool:
	if not Rect2(site.region).encloses(hull):return false
	for b:Vector2 in BAYS38:
		if hull.grow(8.0).has_point(b):return false
	for entry in INFILL40+P023_RESERVED:
		if hull.grow(4.0).intersects(entry):return false
	var nav:=Anchors.describe(site)
	for id:String in nav.nodes:
		var a:Vector3=nav.nodes[id]
		if hull.grow(1.5).has_point(Vector2(a.x,a.z)):return false
		for other:String in nav.edges[id]:
			if id>other:continue
			var b:Vector3=nav.nodes[other]
			var steps:=maxi(1,ceili(a.distance_to(b)/.4))
			for i in range(1,steps):
				var p:=a.lerp(b,float(i)/steps)
				if hull.grow(1.5).has_point(Vector2(p.x,p.z)):return false
	return true

func run()->void:
	root.size=Vector2i(1280,720)
	game=Main.instantiate()
	game.inspection=true
	root.add_child(game)
	game.frame_sampling_active=false
	game.player.set_physics_process(false)
	game.player.enabled=false
	Engine.max_fps=0
	var pivot:=_point(STALL.get_center())
	game.player.global_position=pivot+Vector3(0,.12,-5.5)
	game.player.reset_motion()
	game._update_rural_observers()
	var village:Node3D
	var settled:=false
	for i in 750:
		await physics_frame
		village=game.rural_world.sites.get(SITE_ID)
		settled=village!=null and game.world_stream.is_area_ready(pivot,25.0) and game.rural_world._decor.has(Vector2i(-5,11)) and game.rural_world._decor.has(Vector2i(-5,12))
		if settled:break
	check("actual Bogiston and both relevant decor cells loaded with physical ground",settled)
	if not settled:await done();return
	var home:Dictionary={}
	var site:Dictionary={}
	for row:Dictionary in village.homes:
		if row.id==HOME:home=row;break
	for row in Rural.VILLAGES:
		if row.id==SITE_ID:site=row;break
	var rustam:Dictionary=game.rural_life.records.get("bog_rustam",{})
	var mavluda:Dictionary=game.rural_life.records.get("bog_mavluda",{})
	check("real old home and both persistent family identities, no invented caretaker or new home",
		home.get("household")==FAMILY and rustam.get("home")==HOME and mavluda.get("home")==HOME and rustam.get("family")==FAMILY and mavluda.get("family")==FAMILY)
	check("exact #61 footprint areas, distinct stall and yard, 1.8 metre reserved access",
		YARD.size==Vector2(8,6) and STALL.size==Vector2(4,3) and not YARD.intersects(STALL) and absf(YARD.position.y-STALL.end.y)<.001 and is_equal_approx(ACCESS.size.x,1.8))
	check("whole footprint clear of exact legacy graph, #38 bays, #40 infill and p023 reserved routes",
		not site.is_empty() and _away_from_original(site,YARD.merge(STALL).merge(ACCESS)))
	rows["yard"]=_section(YARD)
	rows["stall"]=_section(STALL)
	rows["access"]=_section(ACCESS)
	check("native dry outdoor 8x6 envelope clear before installing anything",rows.yard.ok,rows.yard)
	check("native dry separate 4x3 stall envelope clear before installing anything",rows.stall.ok,rows.stall)
	check("native dry access corridor clear without terrain or tree modification",rows.access.ok,rows.access)
	var total_min:=minf(rows.yard.min_y,minf(rows.stall.min_y,rows.access.min_y))
	var total_max:=maxf(rows.yard.max_y,maxf(rows.stall.max_y,rows.access.max_y))
	check("shared elevation band suitable for follow-up source review, not approval for an animal or placement",
		total_max-total_min<=.24,{"min_y":total_min,"max_y":total_max})
	await done()

func done()->void:
	var ok:=checks.all(func(item):return item.passed)
	var f:=FileAccess.open("res://build/livestock-shelter-survey.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed":ok,"checks":checks,"native_sections":rows,"engine":Engine.get_version_info().string,
		"scope":"Read-only footprint in disposable native Main. No instantiated shelter, stations, livestock, or ownership activation."},"\t"))
	f.close()
	game.soundscape.shutdown()
	var deadline:=Time.get_ticks_msec()+1800
	while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<deadline:await process_frame
	game.queue_free()
	for i in 12:await physics_frame
	print("OROM_LIVESTOCK_FOOTPRINT_"+("OK" if ok else "REFUSED")+" checks="+str(checks.size()))
	quit(0 if ok else 1)
