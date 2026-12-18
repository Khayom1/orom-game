extends SceneTree
## QA-only. Uses unchanged OROM terrain source, no save writes, site/RNG/roster or production mounting.
const Terrain = preload("res://game/world_stream.gd")
const Layout = preload("res://game/rural_layout.gd")
const Surface = preload("res://shaders/rural_terrain.gdshader")
const Sampler = preload("res://qa/panj_full/sampler.gd")
const Home = preload("res://assets/panj_housing/H18/house.tscn")
var actor: CharacterBody3D
var terrain
var game
var probes := 0
var missed := 0
var tick_count := 0
var route_footprint:=PackedVector2Array()
var observed_humans:Dictionary={}
var lot_humans:Dictionary={}
var human_min_dist:=INF
var conflict_sample_count:=0
func sample_group():
	conflict_sample_count+=1
	for obj in get_nodes_in_group("orom_human"):
		if not obj is Node3D or not obj.is_inside_tree() or obj==game.player:continue
		var pos:Vector3=obj.global_position
		var xy:=Vector2(pos.x,pos.z)
		var id:=str(obj.get_path())
		observed_humans[id]=true
		if Geometry2D.is_point_in_polygon(xy,route_footprint):
			lot_humans[id]=true;human_min_dist=0.0
		for i in route_footprint.size():
			var v:Vector2=Geometry2D.get_closest_point_to_segment(xy,route_footprint[i],route_footprint[(i+1)%route_footprint.size()])
			human_min_dist=minf(human_min_dist,v.distance_to(xy))
var summary := {}
func _initialize(): run.call_deferred()
func terrain_hit(xz:Vector2) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x,180,xz.y),Vector3(xz.x,-20,xz.y),1)
	var h:Dictionary = root.world_3d.direct_space_state.intersect_ray(q)
	probes+=1
	if h.is_empty():
		missed+=1
		return -INF
	return h.position.y
func point(t:Transform3D, x:float,z:float) -> Vector3:
	return t * Vector3(x,0,z)
func run():
	var studies=JSON.parse_string(FileAccess.get_file_as_string("res://results/survey.json"))
	if not studies is Array or studies.is_empty():
		push_error("Generate results/survey.json first with qa/survey.gd");quit(1);return
	var row:Dictionary=studies[0]
	var mid:=Vector3(row.center[0],row.center[1],row.center[2])
	var road:=Vector3(row.road_center[0],row.road_center[1],row.road_center[2])
	var inward:=Vector2(row.inward[0],row.inward[1])
	var pose:=Transform3D(Basis(Vector3.UP,atan2(inward.x,inward.y)),mid)
	game=preload("res://game/main.tscn").instantiate()
	game.inspection=true
	root.add_child(game)
	for i in 4:await physics_frame
	if not game.initialized:push_error("Production main did not initialize");quit(9);return
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=mid+Vector3(0,2,0)
	game.player.reset_motion()
	game._update_rural_observers()
	terrain=game.world_stream
	var until:=Time.get_ticks_msec()+70000
	while Time.get_ticks_msec()<until and (not terrain.is_area_ready(mid,30) or not terrain.is_area_ready(road,3)):
		await process_frame
	if not terrain.is_area_ready(mid,30) or not terrain.is_area_ready(road,3):
		push_error("Timed out loading real terrain collision");finish(2);return
	for f in 120:await physics_frame
	game.player.global_position=mid+Vector3(55,2,0)
	game._update_rural_observers()
	var low:=INF;var high:=-INF
	for i in 51:
		for j in 63:
			var p:=point(pose,lerpf(-10.69,14.29,i/50.),lerpf(-21.48,9.48,j/62.))
			var y:=terrain_hit(Vector2(p.x,p.z));low=minf(low,y);high=maxf(high,y)
	var gate_ground_point:=point(pose,-.18,-21.52)
	var gate_ground:=terrain_hit(Vector2(gate_ground_point.x,gate_ground_point.z))
	var road_y:=terrain_hit(Vector2(road.x,road.z))
	summary={"sample_grid_m":0.5,"terrain_samples":probes,"missing_terrain_rays":missed,"road_y":road_y,"min_ground":low,"max_ground":high,"bare_terrain_relief_m":high-low,"max_gap_below_slab_underside_m":mid.y-.258-low,"gate_threshold_above_bare_terrain_m":mid.y+.030-gate_ground,"yaw_rad":atan2(inward.x,inward.y),"trial_house_origin":[mid.x,mid.y,mid.z],"road_id":row.road,"site_adopted":false}
	var road_grade_max:=0.0
	var last_y:=road_y
	var a:=Vector2(road.x,road.z)
	var b:=Vector2(gate_ground_point.x,gate_ground_point.z)
	var length:=a.distance_to(b)
	var sections:=ceili(length/.45)
	for i in range(1,sections+1):
		var at:=a.lerp(b,i/float(sections))
		var h:=terrain_hit(at)
		road_grade_max=maxf(road_grade_max,absf(h-last_y)/(length/sections));last_y=h
	var bounds_xz:=Rect2()
	var footprint:=PackedVector2Array()
	for offset in [Vector2(-10.69,-21.48),Vector2(14.29,-21.48),Vector2(14.29,9.48),Vector2(-10.69,9.48)]:
		var w:=point(pose,offset.x,offset.y)
		var xy:=Vector2(w.x,w.z)
		bounds_xz=(Rect2(xy,Vector2.ZERO) if footprint.is_empty() else bounds_xz.expand(xy));footprint.append(xy)
	route_footprint=footprint
	var conflicts:Array=[]
	var approach_conflicts:Array=[]
	var cells:=bounds_xz.expand(a).grow(2)
	for cellx in range(floori(cells.position.x/64.),floori(cells.end.x/64.)+1):
		for cellz in range(floori(cells.position.y/64.),floori(cells.end.y/64.)+1):
			var key:=Vector2i(cellx,cellz)
			var origin:=Vector3((cellx+.5)*64.,0,(cellz+.5)*64.)
			var sampler=Sampler.new(key,origin)
			sampler.prepare(0)
			for tree in sampler.trees:
				var c:Vector3=origin+tree.origin
				var xy:=Vector2(c.x,c.z)
				if Geometry2D.is_point_in_polygon(xy,footprint):
					conflicts.append([c.x,c.z])
				if Geometry2D.get_closest_point_to_segment(xy,a,b).distance_to(xy)<1.0:
					approach_conflicts.append([c.x,c.z])
	summary.merge({"road_to_gate_plan_m":length,"road_to_gate_max_grade":road_grade_max,"road_to_gate_avg_grade":(last_y-road_y)/length,"world_aabb_xz":[bounds_xz.position.x,bounds_xz.position.y,bounds_xz.end.x,bounds_xz.end.y],"authored_tree_centers_in_lot":conflicts,"authored_tree_centers_within_1m_of_access":approach_conflicts,"npc_traffic_verified":false,"sampled_terrain_rays_total":probes})
	if missed!=0:finish(3);return
	var diagonal:=OS.get_cmdline_user_args().has("--aligned")
	var terrace:=OS.get_cmdline_user_args().has("--terrace") or diagonal
	var ramp_road_waypoint:=Vector3.ZERO
	var ramp_slope_waypoint:=Vector3.ZERO
	var fitted:=OS.get_cmdline_user_args().has("--fitted") or terrace
	summary["fitted_overlay"]=fitted
	summary["runtime"]="production main, inspection, headless Godot 4.6.3"
	if fitted:
		var base:=Node3D.new();base.transform=pose;root.add_child(base)
		var underside:=-.258
		var bottom:=low-mid.y-.06
		var fill:=StaticBody3D.new();base.add_child(fill)
		var fc:=CollisionShape3D.new();var box:=BoxShape3D.new()
		box.size=Vector3(24.98,underside-bottom,30.96);fc.shape=box;fc.position=Vector3(1.80,(bottom+underside)*.5,-6.0);fill.add_child(fc)
		var fm:=MeshInstance3D.new();var bm:=BoxMesh.new();bm.size=box.size;fm.mesh=bm;fm.position=fc.position
		var stone:=StandardMaterial3D.new();stone.albedo_color=Color("#a7997e");fm.material_override=stone;fill.add_child(fm)
		# Real walkable, removable capped approach from native ground to the authored pedestrian path.
		var z0:=-32.45 if terrace else -24.20;var z1:=-22.05 if terrace else -20.85
		var normal:=Vector2(0,1)
		var peak:=Vector2(-.18,z1)
		if diagonal:
			var fromroad:Vector3=pose.affine_inverse()*road
			normal=(peak-Vector2(fromroad.x,fromroad.z)).normalized()
		var right:=Vector2(normal.y,-normal.x)
		var rootxz:=peak+normal*(z0-z1)
		var startp:=point(pose,rootxz.x,rootxz.y)
		ramp_road_waypoint=startp;ramp_slope_waypoint=point(pose, peak.x-normal.x*2.0, peak.y-normal.y*2.0)
		var entry_h:=terrain_hit(Vector2(startp.x,startp.z))-mid.y-.025
		var top_h:=.036
		var corners:=PackedVector3Array()
		for z in [z0,z1]:
			for x in [-.98,.62]:
				var w:Vector2=peak+right*(x+.18)+normal*(z-z1)
				corners.append(Vector3(w.x,entry_h if z==z0 else top_h,w.y));corners.append(Vector3(w.x,entry_h-.17,w.y))
		var hull:=ConvexPolygonShape3D.new();hull.points=corners
		var rc:=CollisionShape3D.new();rc.shape=hull;fill.add_child(rc)
		var rm:=MeshInstance3D.new();rm.mesh=build_ramp(corners);rm.material_override=stone;fill.add_child(rm)
		summary["plinth_thickness_m"]=underside-bottom;summary["min_ground_overlap_m"]=low-(mid.y+bottom)
		summary["ramp_crossing_grade"]=(top_h-entry_h)/(z1-z0);summary["ramp_width_m"]=1.6
	
		if terrace:
			var landing:=CollisionShape3D.new();var lshape:=BoxShape3D.new()
			lshape.size=Vector3(1.60, .15, 1.60);landing.shape=lshape
			landing.position=Vector3(-.18, top_h-.075,z1+.80);fill.add_child(landing)
			var lm:=MeshInstance3D.new();var lb:=BoxMesh.new();lb.size=lshape.size;lm.mesh=lb
			lm.position=landing.position;lm.material_override=stone;fill.add_child(lm)
			var toe:=Vector2(startp.x,startp.z)
			var track_len:=a.distance_to(toe);var n:=ceili(track_len/.45)
			var y_previous:=road_y;var steepest:=0.
			for k in range(1,n+1):
				var pk:=a.lerp(toe,k/float(n));var yk:=terrain_hit(pk)
				steepest=maxf(steepest, absf(yk-y_previous)/(track_len/n));y_previous=yk
			var near_path:Array=[]
			var cap:=point(pose,peak.x,peak.y);var capxz:=Vector2(cap.x,cap.z)
			var rect:=Rect2(a, Vector2.ZERO).expand(b).expand(toe).expand(capxz).grow(3)
			for ix in range(floori(rect.position.x/64.),floori(rect.end.x/64.)+1):
				for iz in range(floori(rect.position.y/64.),floori(rect.end.y/64.)+1):
					var origin:=Vector3((ix+.5)*64.,0,(iz+.5)*64.)
					var sd=Sampler.new(Vector2i(ix,iz),origin);sd.prepare(0)
					for tree in sd.trees:
						var w:Vector3=origin+tree.origin;var q:=Vector2(w.x,w.z)
						if minf(Geometry2D.get_closest_point_to_segment(q,a,toe).distance_to(q),minf(Geometry2D.get_closest_point_to_segment(q,toe,capxz).distance_to(q),Geometry2D.get_closest_point_to_segment(q,capxz,b).distance_to(q)))<2.:near_path.append([q.x,q.y])
			summary.merge({"ramp_run_m":z1-z0,"flush_gate_landing_m":1.6,"road_to_toe_approach_m":track_len,"road_to_toe_max_native_grade":steepest,"road_to_toe_avg_grade":(y_previous-road_y)/track_len,"tree_centers_within_2m_of_fitted_access":near_path,"terrace_overlay":true,"ramp_aligned_to_road":diagonal})

	var home:Node3D=Home.instantiate();home.transform=pose;root.add_child(home)
	actor=CharacterBody3D.new();actor.floor_snap_length=.2
	var shape:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.28;capsule.height=1.64;shape.shape=capsule;actor.add_child(shape);root.add_child(actor)
	actor.position=Vector3(road.x,road_y+.86,road.z)
	var route:=[point(pose,-.18,-24),point(pose,-.18,-22),point(pose,-.18,-20.7),point(pose,0,-10),point(pose,0,-8.1),point(pose,0,-5.3),point(pose,0,.14),point(pose,-3.55,.14),point(pose,-3.55,2.28)]
	var labels:=["road_to_yard","outside_gate","inside_gate","yard","porch","entered_house","hall","elder_door","elder_bedroom"]
	if terrace:
		route[0]=ramp_slope_waypoint;route.insert(0,ramp_road_waypoint);labels.insert(0,"slope_ramp_toe")
	var passed:Array=[]
	for i in route.size():
		if await go(route[i]):
			passed.append(labels[i])
		else:
			summary["blocked_at"]=labels[i];break
	summary["continuous_waypoints_passed"]=passed
	summary["continuous_walk_ticks"]=tick_count
	summary.merge({"human_observation_samples":conflict_sample_count,"active_human_count_seen":observed_humans.size(),"active_humans_in_lot":lot_humans.keys(),"closest_observed_human_to_lot_m":human_min_dist if human_min_dist!=INF else null,"scope":"Short active orom_human group sample only; not a whole-day NPC traffic, new-resident or navmesh test."})
	summary["last_capsule_center"]=[actor.position.x,actor.position.y,actor.position.z]
	summary["slab_fully_supported_with_5cm_tolerance"]=summary.max_gap_below_slab_underside_m<=.05
	finish(0)
func build_ramp(c:PackedVector3Array)->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0,2,4,2,6,4,0,4,1,1,4,5,2,3,6,3,7,6,0,1,2,2,1,3,4,6,5,5,6,7,1,5,3,3,5,7]:
		st.add_vertex(c[i])
	st.generate_normals();return st.commit()
func go(pos:Vector3)->bool:
	var ticks:=ceili(actor.position.distance_to(pos)*60/3.5)+250
	for f in ticks:
		await physics_frame
		var d:=Vector2(pos.x-actor.position.x,pos.z-actor.position.z)
		if d.length()<.08:return true
		var dir:=d.normalized()*minf(3.5,d.length()*35.)
		actor.velocity=Vector3(dir.x,minf(0,actor.velocity.y)-.4,dir.y)
		actor.move_and_slide();tick_count+=1
		if tick_count%30==1:sample_group()
	return false
func finish(code:int):
	print(JSON.stringify(summary))
	var f:=FileAccess.open(("res://results/stream_trial_aligned.json" if OS.get_cmdline_user_args().has("--aligned") else ("res://results/stream_trial_terrace.json" if OS.get_cmdline_user_args().has("--terrace") else ("res://results/stream_trial_fitted.json" if OS.get_cmdline_user_args().has("--fitted") else "res://results/stream_trial.json"))),FileAccess.WRITE);f.store_string(JSON.stringify(summary,"  "))
	if is_instance_valid(game): game.queue_free()
	quit(code)
