extends Node3D
## Friends host-only, query-only remote roadway. Ordinary player raycasts
## cannot see this layer. A guest never creates a floor, moves the host's
## original stream, or invents a highway where native geometry is absent.
const REMOTE_FLOOR:=1<<21
const REMOTE_FOOT:=1<<22
const LIMIT:=8
const PAGE_RADIUS:=210.
const LOCAL_OVERLAP:=160.
var road:Node3D
var pages:Dictionary={}
var feet:Array[StaticBody3D]=[]
var max_pages:=0
var total_faces:=0
func setup(geo:Node3D)->void:
	road=geo;global_transform=road.global_transform
func _foot(index:int,p:Vector3)->void:
	while feet.size()<=index:
		var body:=StaticBody3D.new();body.collision_layer=REMOTE_FOOT;body.collision_mask=0
		body.name="RemoteCurbOccupant"+str(feet.size())
		var shape:=CapsuleShape3D.new();shape.radius=.37;shape.height=1.63
		var col:=CollisionShape3D.new();col.shape=shape;col.position.y=.82;body.add_child(col)
		add_child(body);feet.append(body)
	feet[index].global_position=p
func _release(page:int)->void:
	var b:StaticBody3D=pages[page]
	b.collision_layer=0;remove_child(b);b.queue_free();pages.erase(page)
func refresh(remote_poses:Array,host:Vector3)->void:
	if not is_instance_valid(road):return
	var needed:Dictionary={};var i:=0
	for p:Variant in remote_poses:
		if i>=2:break
		if not p is Vector3 or not p.is_finite():continue
		_foot(i,p);i+=1
		var at:=Vector2(p.x,p.z)
		var map:Vector3=road.nearest(at)
		if not map.is_finite() or map.z>180. or p.distance_squared_to(host)<LOCAL_OVERLAP*LOCAL_OVERLAP:continue
		# The original native village mesh exists independently of corridor
		# streaming. The seam uses the same filter as route_corridor._solid.
		for cell in road.cell_bounds.size():
			var box:Rect2=road.cell_bounds[cell]
			var d:=at.distance_to(at.clamp(box.position,box.end))
			if d>PAGE_RADIUS:continue
			if not needed.has(cell) or d<float(needed[cell]):needed[cell]=d
	while feet.size()>i:
		var b:StaticBody3D=feet.pop_back();b.collision_layer=0;remove_child(b);b.queue_free()
	var order:=needed.keys();order.sort_custom(func(a,b):return needed[a]<needed[b])
	if order.size()>LIMIT:order.resize(LIMIT)
	for k:int in pages.keys():
		if k not in order:_release(k)
	for k:int in order:
		if pages.has(k):continue
		var b:=_page(k)
		if b!=null:pages[k]=b
	max_pages=maxi(max_pages,pages.size())
func _page(k:int)->StaticBody3D:
	# Native cross-section triangles only. Most pages need only the existing
	# carriageway [2,3,4]; the two signed layovers also use native gravel.
	# No new centerline, terrain heights, visible mesh, or stream mutation.
	var span:Vector2i=road.cell_ranges[k]
	var vertices:=PackedVector3Array()
	for j in range(span.x,span.y):
		if road.visible_interval[j]==0:continue
		var a:PackedVector3Array=road._ring(j);var b:PackedVector3Array=road._ring(j+1)
		# Include only the two actual minibus layover tapers' packed gravel
		# verge, from the same native cross-section. No remote invented road.
		var ring_station:float=road.station[j]
		var a_stop:=ceilf((road.highway_stations.x+80.)/56.)*56.+28.
		var b_stop:=floorf((road.highway_stations.y-108.)/56.)*56.+28.
		var turnout:=minf(absf(ring_station-a_stop),absf(ring_station-b_stop))<=54.
		for col in range(1 if turnout else 2,5 if turnout else 4):
			var six:=[a[col],b[col],a[col+1],a[col+1],b[col],b[col+1]]
			for t:int in [0,3]:
				var largest:=0.
				for e in 3:
					var v:Vector3=six[t+e]
					largest=maxf(largest,maxf(absf(v.x),absf(v.z)))
				if largest<road.NATIVE_HALF-62.:continue
				for e in 3:
					var v:Vector3=six[t+e];var bound:=maxf(absf(v.x),absf(v.z))
					if bound<road.NATIVE_HALF:
						var native_y:float=road._native(v.x,v.z)
						if is_finite(native_y):v.y=lerpf(native_y-.24,v.y,smoothstep(road.NATIVE_HALF-52.,road.NATIVE_HALF-3.,bound))
					vertices.append(v)
	if vertices.is_empty():return null
	var tri:=ConcavePolygonShape3D.new();tri.backface_collision=true;tri.set_faces(vertices)
	var b:=StaticBody3D.new();b.name="SupplementalRoad_"+str(k);b.collision_layer=REMOTE_FLOOR;b.collision_mask=0
	var c:=CollisionShape3D.new();c.shape=tri;b.add_child(c);add_child(b)
	total_faces+=vertices.size()/3
	return b
func clear()->void:
	for k:int in pages.keys():_release(k)
	while not feet.is_empty():
		var b:StaticBody3D=feet.pop_back();b.collision_layer=0;remove_child(b);b.queue_free()
