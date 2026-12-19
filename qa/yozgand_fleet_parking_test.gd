extends SceneTree
## Dedicated whole-district parking QA, independent of car rendering and bucket order.
## godot --headless --path . --script qa/yozgand_fleet_parking_test.gd

const PARK = preload("res://game/yozgand/district_fleet_parking.json")
const LAND = preload("res://game/yozgand/yozgand.json")
const HOMES = preload("res://world/yozgand/family_sites.json")
const CIVIC = preload("res://game/yozgand/civic.json")
const FRONT = preload("res://game/yozgand/frontages.json")
const GARDENS = preload("res://assets/yozgand_real/garden_rows.json")
const BAY_HALF := Vector2(1.85, 2.9) # Includes space for doors, beyond a 2m × 5.1m car.
var failures: Array[String] = []
var checks := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok: failures.append(msg)

func _initialize() -> void:
	call_deferred("_run")

func v(a: Array) -> Vector2:
	return Vector2(a[0],a[1])

func rectangle(p: Vector2, yaw: float, half: Vector2) -> PackedVector2Array:
	var q := PackedVector2Array()
	for s in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
		q.append(p+(half*s).rotated(-yaw))
	return q

func point_distance(p: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p,poly): return 0.0
	var nearest := INF
	for i in poly.size():
		nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
	return nearest

func ring(a: Array) -> PackedVector2Array:
	var q := PackedVector2Array()
	for pt in a: q.append(v(pt))
	return q

func segment_distance(a: Vector2, b: Vector2, polygon: PackedVector2Array) -> float:
	var distance := minf(point_distance(a,polygon),point_distance(b,polygon))
	for i in polygon.size():
		var c := polygon[i]
		var d := polygon[(i+1)%polygon.size()]
		if Geometry2D.segment_intersects_segment(a,b,c,d) != null: return 0.0
		distance = minf(distance,c.distance_to(Geometry2D.get_closest_point_to_segment(c,a,b)))
	return distance

func clearance(lines: Array, polygon: PackedVector2Array) -> float:
	var nearest := INF
	for line in lines:
		for i in range(1,line[0].size()):
			var d := segment_distance(v(line[0][i-1]),v(line[0][i]),polygon)
			nearest = minf(nearest,d-float(line[1]))
	return nearest

func _run() -> void:
	var world = preload("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(world)
	var spawn: Vector3 = world.arrival_marker()
	world.set_visit_focus(spawn)
	for i in 6: await physics_frame
	check(world.build_ok, "district construction")
	var slots: Array = PARK.data.slots
	check(slots.size()==4,"expected four independently approved bays")
	var sites: Array = []
	for h in HOMES.data.placements: sites.append(ring(h.lot_corners))
	for h in CIVIC.data: sites.append(ring(h.polygon))
	for h in LAND.data.buildings: sites.append(ring(h.footprint))
	for f in LAND.data.fields: sites.append(ring(f.polygon))
	for g in GARDENS.data: sites.append(rectangle(v(g.p),deg_to_rad(float(g.yaw)),v(g.size)*.5))
	var lines: Array = [[LAND.data.north_ditch,1.65]]
	for r in LAND.data.roads: lines.append([r.points,float(r.width_m)*.5+1.05])
	for h in HOMES.data.placements: lines.append([[h.gate_xz,h.road_join_xz],1.6])
	for c in CIVIC.data: lines.append([[c.gate,c.join],2.0])
	for f in FRONT.data.borders: lines.append([f.points,.45])
	for f in FRONT.data.gate_aprons: lines.append([f.points,1.1])
	var dressing: Array = []
	for t in world.get_node("OrchardsCourtyardsAndTreeLines").placed:
		dressing.append([Vector2(t[0],t[1]),[2.6,4.5,3.5,.85,1.35][int(t[2])]])
	for t in world.get_node("WesternOrchardAndWindbreak").placed: dressing.append([t.point,t.radius])
	for t in world.get_node("YozgandStreetCourts").placements: dressing.append([t.p,t.r])
	var rural=world.get_node("UtilitiesVineyardsAndFarmLife")
	for t in rural.pole_positions: dressing.append([v(t),.55])
	for t in rural.garden_positions: dressing.append([v(t),4.8])
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var bays: Array = []
	var pair_count := 0
	var min_bay_gap := INF
	var farthest := 0.0
	var nearest := INF
	var ground_rays := 0
	var max_rise := 0.0
	var box := BoxShape3D.new()
	box.size=Vector3(2.4,2.3,5.5)
	for i in slots.size():
		var s: Dictionary = slots[i]
		var p := Vector2(s.x,s.z)
		var yaw := deg_to_rad(float(s.yaw_deg))
		var bay := rectangle(p,yaw,BAY_HALF)
		var distance := Vector2(spawn.x,spawn.z).distance_to(p)
		nearest = minf(nearest,distance); farthest = maxf(farthest,distance)
		check(distance<80.0 and point_distance(Vector2(spawn.x,spawn.z),bay)>3.0, "player clearance or locality: %d"%i)
		for other in bays:
			pair_count += 1
			check(Geometry2D.intersect_polygons(bay,other).is_empty(),"bay intersection at %d"%i)
			for pt in bay: min_bay_gap=minf(min_bay_gap,point_distance(pt,other))
			for pt in other: min_bay_gap=minf(min_bay_gap,point_distance(pt,bay))
		bays.append(bay)
		var clears_sites := true
		for area in sites:
			if not Geometry2D.intersect_polygons(bay,area).is_empty(): clears_sites=false;break
		check(clears_sites,"building, lot or growing land: %d"%i)
		check(clearance(lines,bay)>.01,"street, gate path or frontage: %d"%i)
		var clears_props := true
		for feature in dressing:
			if point_distance(feature[0],bay)<float(feature[1])+.05: clears_props=false;break
		check(clears_props,"tree, post, trellis or courtyard feature: %d"%i)
		var floor_max := -INF
		var floor_min := INF
		var wheel_points := rectangle(p,yaw,Vector2(.93,1.72)); wheel_points.append(p)
		for wheel in wheel_points:
			var y: float = world.visit_floor_at(wheel.x,wheel.y)
			var q := PhysicsRayQueryParameters3D.create(Vector3(wheel.x,y+1.2,wheel.y),Vector3(wheel.x,y-1.5,wheel.y),1|16)
			var hit := space.intersect_ray(q)
			check(not hit.is_empty(),"missing ground support %d"%i)
			if hit.is_empty(): continue
			ground_rays += 1
			check(hit.normal.y>.93 and absf(hit.position.y-y)<.28,"unsafe ground under car %d"%i)
			floor_max = maxf(floor_max,hit.position.y);floor_min=minf(floor_min,hit.position.y)
		if is_finite(floor_max):
			max_rise=maxf(max_rise,floor_max-floor_min)
			check(floor_max-floor_min<.23,"wheel support too uneven %d"%i)
			var test := PhysicsShapeQueryParameters3D.new()
			test.shape=box;test.collision_mask=1|2|4|8|16
			test.transform=Transform3D(Basis(Vector3.UP,yaw),Vector3(p.x,floor_max+.17+box.size.y*.5,p.y))
			var hits:=space.intersect_shape(test,1)
			check(hits.is_empty(),"solid obstacle inside car %d: %s"%[i,hits])
	print("DISTRICT_FLEET_PARKING slots=%d pairs=%d wheel_and_centre_rays=%d dressing=%d check_count=%d nearest_m=%.2f farthest_m=%.2f min_reserved_bay_gap_m=%.3f max_wheel_height_span_m=%.3f failures=%d"%[slots.size(),pair_count,ground_rays,dressing.size(),checks,nearest,farthest,min_bay_gap,max_rise,failures.size()])
	for msg in failures: printerr(msg)
	quit(1 if not failures.is_empty() else 0)
