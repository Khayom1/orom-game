extends SceneTree
## Same stock Solo geometry and schedule, alternate A/B order, real CPU time.
## Baseline functions below are unchanged query bodies from commit 7a7e7bf.
class BeforeRoute extends "res://game/yozgand/route_corridor.gd":
	func baseline(p:Vector2)->Vector3:
		var best:=INF;var nearest_q:=-1;var nearest_t:=0.
		for q in _query_segments(_key(p)):
			var a:=_segment_origins[q];var d:=_segment_steps[q]
			var t:=clampf((p-a).dot(d)/_segment_length2[q],0.,1.)
			var ds:=p.distance_squared_to(a+d*t)
			if ds<best:best=ds;nearest_q=q;nearest_t=t
		if nearest_q<0:return Vector3(INF,INF,INF)
		var q:=nearest_q
		return Vector3(lerpf(station[q],station[q+1],nearest_t),lerpf(frames[q].y,frames[q+1].y,nearest_t),sqrt(best))
class BeforePeople extends "res://game/people/district_people.gd":
	func baseline(here:Vector3)->Dictionary:
		var available:={}
		for tag:String in landmarks:
			var c:Vector3=landmarks[tag][0]
			if Vector2(c.x-here.x,c.z-here.z).length_squared()<(OUT_M+15.)*(OUT_M+15.):available[tag]=true
		return available
var bad:=0
var checks:=0
var route:Node3D
var old:=BeforeRoute.new()
var district:Node3D
var old_d:=BeforePeople.new()
func _initialize()->void:run.call_deferred()
func test(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		if bad<4:printerr("BROADPHASE_FAIL ",label)
		bad+=1
func ticks(n:int)->void:
	for _j in n:await physics_frame
func time_route(target:Callable,points:PackedVector2Array,loops:int)->int:
	var start:=Time.get_ticks_usec()
	for _i in loops:
		for p in points:target.call(p)
	return Time.get_ticks_usec()-start
func time_landmarks(target:Callable,points:PackedVector3Array,loops:int)->int:
	var start:=Time.get_ticks_usec()
	for _i in loops:
		for p in points:target.call(p)
	return Time.get_ticks_usec()-start
func run()->void:
	RenderingServer.set_render_loop_enabled(false)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(6)
	var game:=current_scene
	game.find_child("SoloButton",true,false).pressed.emit()
	for i in 2400:
		await physics_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
	if not is_instance_valid(game.session) or game._loading or not game.session.active():printerr("BROADPHASE cannot boot Solo");quit(2);return
	var world:Node3D=game.session.world
	route=world.corridor;district=world.get_node("DistrictMarketLife/DistrictResidents")
	old.frames=route.frames;old.station=route.station;old._segment_steps=route._segment_steps;old._segment_length2=route._segment_length2;old._segment_origins=route._segment_origins;old.segments=route.segments
	var samples:=PackedVector2Array();var before_checks:=0;var after_checks:=0
	for g in range(0,ceili(route.length_m)+1,6):
		var pt:Vector3=route.point_at(g);var p:=Vector2(pt.x,pt.z)
		for offset:Vector2 in [Vector2.ZERO,Vector2(-2.55,1.5),Vector2(19.1,-7.875),Vector2(85.1,100.1),Vector2(-155.1,.25)]:
			var q:=p+offset
			test(old.baseline(q)==route.nearest(q),"station "+str(g))
			test(old.baseline(q)==route.nearest(q),"warm station "+str(g))
			if offset==Vector2.ZERO:samples.append(q)
			before_checks+=old._query_segments(old._key(q)).size();after_checks+=route._local_segments(q).size()
	# Check exact tile boundaries, off-map cells, curvature ties at original
	# vertices, and FIFO eviction with more unique keys than the hard budget.
	for g in range(0,route.frames.size(),3):
		var pt:Vector3=route.frames[g];var p:=Vector2(pt.x,pt.z)
		var corner:Vector2=(p/25.).floor()*25.
		for o:Vector2 in [Vector2.ZERO,Vector2(.0005,-.001),Vector2(-.001,.0005),Vector2(4500,-5525)]:
			for repeat in 2:test(old.baseline(corner+o)==route.nearest(corner+o),"tile edge")
		test(old.baseline(p)==route.nearest(p),"shared vertex")
	test(route._near_cache.size()<=route.NEAR_CACHE_LIMIT,"bounded cache")
	var ntimes:=[];var otimes:=[]
	for i in 7:
		if i%2==0:
			otimes.append(time_route(old.baseline,samples,5));ntimes.append(time_route(route.nearest,samples,5))
		else:
			ntimes.append(time_route(route.nearest,samples,5));otimes.append(time_route(old.baseline,samples,5))
	otimes.sort();ntimes.sort()
	print("ROUTE_CPU_METRIC ",JSON.stringify({"basis":"existing stock route geometry","projection_tests_before":before_checks,"projection_tests_after":after_checks,"samples_per_timing_batch":5*samples.size(),"median_before_us":otimes[3],"median_after_us":ntimes[3],"before_us":otimes,"after_us":ntimes}))
	var queries:=PackedVector3Array();var lb:=0;var la:=0
	for phase in 2:
		if phase==1:
			var destination:Vector3=world.panj.approach_origin+Vector3.UP*.16
			game.session.visitor.reset_motion();game.session.visitor.global_position=destination
			game.session.visitor.last_safe_position=destination;world.set_visit_focus(destination)
			for _tick in 500:
				if world.panj.built:break
				await physics_frame
			district._anchors()
			test(district.landmarks.has("panj_school"),"streamed Panj landmark included")
		old_d.landmarks=district.landmarks
		for tag:String in district.landmarks:
			var p:Vector3=district.landmarks[tag][0]
			for dx:float in [-68.001,-68.,-67.999,0.,67.999,68.,68.001]:
				var q:=p+Vector3(dx,113.5,0.);queries.append(q)
				test(old_d.baseline(q)==district._near_landmarks(q),"membership "+tag)
		for p:Vector3 in [Vector3.ZERO,Vector3(4500.,0.,-6000.),Vector3(0.,0.,-64.)]:
			test(old_d.baseline(p)==district._near_landmarks(p),"signed grid")
	for q in queries:
		lb+=old_d.landmarks.size()
		for j in range(floori((q.z-68.)/64.),floori((q.z+68.)/64.)+1):
			for i in range(floori((q.x-68.)/64.),floori((q.x+68.)/64.)+1):
				var k:=Vector2i(i,j)
				if district.landmark_cells.has(k):la+=district.landmark_cells[k].size()
	otimes=[];ntimes=[]
	for i in 7:
		if i%2==0:
			otimes.append(time_landmarks(old_d.baseline,queries,2));ntimes.append(time_landmarks(district._near_landmarks,queries,2))
		else:
			ntimes.append(time_landmarks(district._near_landmarks,queries,2));otimes.append(time_landmarks(old_d.baseline,queries,2))
	otimes.sort();ntimes.sort()
	print("NPC_CPU_METRIC ",JSON.stringify({"basis":"all actual gates before/after Panj stream","distance_tests_before":lb,"distance_tests_after":la,"samples_per_timing_batch":2*queries.size(),"median_before_us":otimes[3],"median_after_us":ntimes[3],"before_us":otimes,"after_us":ntimes}))
	print("BROADPHASE_RESULT ",checks-bad,"/",checks," failures=",bad," scale=",ProjectSettings.get_setting("rendering/scaling_3d/scale",1.0))
	old.free();old_d.free();quit(1 if bad else 0)
