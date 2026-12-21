extends "res://qa/yozgand_world_physics_stress.gd"
## Actual title touch -> Solo -> current district physics. Stages *observer and
## clock*; never translates a service car or claims Android hardware timings.
const TT := preload("res://game/yozgand/panj_service_timetable.gd")
const Day := preload("res://game/yozgand/market_day.gd")
var route:Node
var director:Node
var civic:Node3D
var road_lookout:Vector3
var stock_origin:Vector3
var start_ids:Array[int]=[]
var fleet_before:Array[String]=[]

func _stock()->Array[int]:
	var result:Array[int]=[]
	for c:RigidBody3D in game.session.fleet.cars:result.append(c.get_instance_id())
	return result

func _static_clearance(car:RefCounted)->void:
	var len:float=route.loop_length
	var space:=world.get_world_3d().direct_space_state
	var overlaps:=0;var floor_misses:=0;var checked:=0;var wheels:=0;var axle_misses:=0
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=car._shape;query.collision_mask=1
	query.margin=.045
	for i in range(ceili(len*2.)):
		var p:Transform3D=car.pose(float(i)*.5)
		query.transform=Transform3D(p.basis,p*car.collider_center)
		if not space.intersect_shape(query,1).is_empty():overlaps+=1
		var ray:=PhysicsRayQueryParameters3D.create(p.origin+Vector3.UP*.55,p.origin-Vector3.UP*.42,1)
		var hit:=space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y<.86:floor_misses+=1
		if car.skin.WORK_SCENES.has(car.role):
			for wx:float in [-.754,.754]:
				for wz:float in [-1.273,1.292]:
					var at:Vector3=p*Vector3(wx,0,wz)
					var tire:=space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.5,at-Vector3.UP*.42,1))
					wheels+=1
					if tire.is_empty() or tire.normal.y<.86 or absf(tire.position.y-at.y)>.22:axle_misses+=1
		checked+=1
	check(overlaps==0 and floor_misses==0,"entire service loop has ordinary native support and no static body overlap at 0.5 m intervals")
	check(car.body.get_node("ServiceBody").position.is_equal_approx(car.collider_center) and car.body.get_node("ServiceBody").shape==car._shape,"visible chassis and planned sweep agree")
	if wheels>0:check(wheels==4*checked and axle_misses==0,"all four original van axles supported")
	print("SERVICE_AXLES supported=",wheels-axle_misses,"/",wheels)
	print("SERVICE_STATIC probes=",checked," blockers=",overlaps," floor_misses=",floor_misses)

func _stop_clearance()->void:
	var success:=true
	for role:StringName in TT.ROLES:
		var p:Dictionary=director.plans[role]
		var previous:=0.
		for stop:Dictionary in p.stops:
			var abs_s:=fposmod(float(p.origin)+float(stop.offset),float(p.length))
			var cross_gap:=999.
			for crossing:float in director.crossings:
				var g:=absf(crossing-abs_s)
				cross_gap=minf(cross_gap,minf(g,float(p.length)-g))
			print("SERVICE_CURB ",role," ",stop.key," crossing_gap=",cross_gap)
			if stop.offset<=previous or cross_gap<2.4:success=false
			previous=stop.offset
	check(success,"all explicitly routed curb stops are ordered and keep a vehicle half-length clear of pedestrian crossings")

func _take_position(c:RefCounted)->void:
	# Stage the *player* beside the forward service at a supported verge; no
	# teleport or synthetic motion is applied to any service or passenger car.
	var p:Transform3D=c.body.global_transform
	place(p.origin+p.basis.x*4.5+Vector3.UP*.07)

func _exercise(role:StringName,minute:int)->void:
	route.clock.elapsed=float(minute-Day.START)
	place(road_lookout)
	for j in 750:
		await physics_frame
		if director.cars.has(role):break
	if not check(director.cars.has(role),"scheduled "+str(role)+" materializes on the real Panj road"):return
	var c:RefCounted=director.cars[role]
	var body_id:int=c.body.get_instance_id()
	check(c.body.collision_layer==16 and c.body.get_meta(&"district_service")==role and not start_ids.has(body_id),"service is a collision body distinct from privately playable fleet")
	_static_clearance(c)
	_take_position(c);await ticks(50)
	check(c.near_model and c._wheels.size()==4 and is_instance_valid(c.driver) and c.driver.ready_for_animation and c.driver._sitting,"close service has four authored pivots and a seated rig from the packaged roster")
	var first_id:int=body_id
	place(road_lookout)
	var moving:=false
	for j in 1200:
		await physics_frame
		if c.speed>=2.35:moving=true;break
	if not check(moving,"service accelerates away on the ordinary district clock"):return
	var obstacle:Transform3D=c.pose(c.station+6.9)
	place(obstacle.origin+Vector3.UP*.055)
	var start:=actor.global_position
	var stopped:=false
	var minimum:=INF
	for j in 330:
		await physics_frame
		minimum=minf(minimum,actor.global_position.distance_to(c.body.global_position))
		if c.mode==&"yielding" and c.speed<.012:stopped=true;break
	var stand:Vector3=c.body.global_position
	await ticks(28)
	var moved_people:=Vector2(actor.global_position.x-start.x,actor.global_position.z-start.z).length()
	check(stopped and minimum>2.35 and stand.distance_to(c.body.global_position)<.035 and moved_people<.18,
		"native moving service halts before a real pedestrian, remains stopped and does not push them")
	print("SERVICE_YIELD role=",role," min=",minimum," person_move=",moved_people)
	place(road_lookout)
	var resumed:=false;var peak_step:=0.;var dwells:=0
	var previous:Vector3=c.body.global_position;var last_size:int=c.served.size()
	var maximum:=0;var sep:=INF
	for j in 8100:
		await physics_frame
		if not is_instance_valid(c.body):break
		var here:Vector3=c.body.global_position
		peak_step=maxf(peak_step,here.distance_to(previous));previous=here
		resumed=resumed or c.speed>1.4
		maximum=maxi(maximum,director.cars.size())
		for other:RefCounted in director.cars.values():
			if other!=c:sep=minf(sep,other.body.global_position.distance_to(here))
		if c.served.size()>last_size:
			dwells+=1;last_size=c.served.size()
		if c.complete:break
	check(resumed and c.complete and c.served.size()==3,"same dispatch resumes then completes both civic calls and returns to base")
	check(c.wheel_travel>130. and peak_step<.095,"wheels cover the circuit without a visible speed jump or teleport")
	var expected:Array=[]
	for stop:Dictionary in c.plan.stops:expected.append(stop.key)
	check(c.served==expected,"service stops exactly once at each scheduled curb and in route order")
	check(maximum<=2 and director.peak_detailed<=1 and (is_inf(sep) or sep>3.8),"service slots, skins and physical spacing bounded during the trip")
	print("SERVICE_ROUND role=",role," body_id=",first_id," wheels=",c.wheel_travel," peak_step=",peak_step," stops=",c.served," min_service_separation=",sep," deployment=",director.deployment_count)
	place(stock_origin);await ticks(72)
	check(director.cars.is_empty() and route.body==null and _stock()==start_ids,"leaving Panj unloads every service body while the same four owned cars persist")

func run()->void:
	if not check(await mount_solo(),"actual title Solo touch mounts district"):quit(1);return
	route=world.get_node_or_null("PanjMarketTaxi");director=route.get_node_or_null("PanjServiceTraffic")
	if not check(is_instance_valid(director) and director.cars.is_empty(),"service director starts empty in distant Yozgand"):quit(1);return
	civic=world.panj;stock_origin=actor.global_position
	road_lookout=civic.to_global(Vector3(3.,.10,-39.0));start_ids=_stock()
	print("SERVICE_OWNER_FLEET ",start_ids," failures=",game.session.fleet.failures," slots=",game.session.fleet._slots.size())
	check(start_ids.size()==4,"four unchanged playable vehicles before dispatch")
	route.clock.elapsed=1280.-Day.START
	place(road_lookout)
	for j in 940:
		await physics_frame
		if civic.built:break
	await ticks(65)
	if not check(civic.built and director.cars.is_empty(),"civic geometry ready and no off-hours service bodies"):quit(1);return
	check(director.crossings.size()>=6,"authored crosswalk intersections recovered from the existing street map")
	_stop_clearance()
	var args:=OS.get_cmdline_user_args()
	if "--supply" in args:await _exercise(&"market_supply",357)
	elif "--civic" in args:await _exercise(&"civic_reception",451)
	else:await _exercise(&"clinic_transport",645)
	game.return_to_menu();await ticks(8)
	print("PANJ_SERVICE_NATIVE ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
