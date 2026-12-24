extends RefCounted
## A small *local* bypass, not a new destination or a wandering behaviour.
## One candidate edge per physics tick shared across the entire district.
## Only used after a measured stall, on an explicitly authorised street leg.
const WIDTHS:=[.90,1.40,1.95]
const SAMPLE:=.36
const TownPlan:=preload("res://game/rural_layout.gd")
static var used_frame:=-1
var pending:=PackedVector3Array()
var along:=PackedVector3Array()
var origin:=Vector3.ZERO
var trial:=0
var edge:=0
var attempts:=0
var accepted:=0
var support_queries:=0
var _shape:CapsuleShape3D
var _query:=PhysicsShapeQueryParameters3D.new()
var _legal_at:=Vector3.INF
var _legal_until:=0.
var _legal_dir:=Vector3.ZERO
var _pass:=true

# Static authored Panj street segments. Store exact bounds/centrelines just
# once; frequent moving-foot guards no longer rebuild and scan every town
# street twice for a resident's single 6–18 cm look-ahead.
const PANJ_CELL:=8.
static var _road_bins:Dictionary={}
static func on_panj_lane(point:Vector2,inclusive:bool=false)->bool:
	if _road_bins.is_empty():
		for row:Dictionary in TownPlan.CHASHMASOR_STREETS:
			var w:float=row.width+.30
			for i in range(1,row.points.size()):
				var a:Vector3=row.points[i-1];var b:Vector3=row.points[i]
				var u:=Vector2(a.x,a.z);var v:=Vector2(b.x,b.z)
				var box:=Rect2(u,Vector2.ZERO).expand(v).grow(w)
				var seg:=[box,u,v,w*w]
				for z in range(floori(box.position.y/PANJ_CELL),floori(box.end.y/PANJ_CELL)+1):
					for x in range(floori(box.position.x/PANJ_CELL),floori(box.end.x/PANJ_CELL)+1):
						var k:=Vector2i(x,z)
						if not _road_bins.has(k):_road_bins[k]=[]
						_road_bins[k].append(seg)
	var k:=Vector2i(floori(point.x/PANJ_CELL),floori(point.y/PANJ_CELL))
	if not _road_bins.has(k):return false
	for seg:Array in _road_bins[k]:
		var box:Rect2=seg[0]
		if not box.has_point(point):continue
		var d:=Geometry2D.get_closest_point_to_segment(point,seg[1],seg[2]).distance_squared_to(point)
		if d<float(seg[3]) or (inclusive and d==float(seg[3])):return true
	return false

func outside(district:Node3D,p:Vector3)->bool:
	var roads:RefCounted=district.get("home_life")
	if not roads or not roads._outside_lane(p):return false
	var town:=district.land.get("panj") as Node3D
	if not is_instance_valid(town) or not town.built:return true
	var at:Vector3=town.to_local(p)
	if absf(at.x)>130. or at.z>6. or at.z< -188.:return true
	if town.arrival_asphalt_at(p):return false
	var legacy:Vector3=at+town.LEGACY_ARRIVAL
	var pos:=Vector2(legacy.x,legacy.z)
	return not on_panj_lane(pos)

func can_step(actor:CharacterBody3D,vel:Vector3,dt:float,authorised_direct:bool)->bool:
	var here:=actor.global_position
	var heading:=vel.slide(Vector3.UP).normalized()
	if heading.is_zero_approx():return true
	var district:=actor.get_parent() as Node3D
	if not district or not district.has_method("foot"):return false
	# An intentionally authored taxi crossing is not permission to veer
	# into traffic during a bypass. Revalidate after each corner; short steps
	# and the forward guard prevent a rounded capsule drifting into the lane.
	if authorised_direct and along.is_empty():return true
	_legal_until-=dt
	if _legal_until>0. and here.distance_squared_to(_legal_at)<.045*.045 and heading.dot(_legal_dir)>.99:return _pass
	_legal_at=here;_legal_dir=heading;_legal_until=.11
	_pass=outside(district,here+heading*.065) and outside(district,here+heading*.18)
	return _pass


func reset()->void:
	pending.clear();along.clear();edge=0;trial=0;_legal_until=0.

func begin(actor:CharacterBody3D,goal:Vector3)->void:
	pending.clear();along.clear();edge=0;origin=actor.global_position
	var raw:Vector3=(goal-origin).slide(Vector3.UP)
	if raw.length()<.48:return
	var front:=raw.normalized()
	var right:=Vector3(front.z,0.,-front.x)
	var index:=trial%6;trial+=1;attempts+=1
	var w:float=WIDTHS[index/2]*(1. if index%2==0 else -1.)
	# First move slightly back out of physical contact before passing; never
	# jump the corner. Rejoin this exact leg, not a different way across town.
	var ahead:=front*minf(raw.length(),2.35+absf(w)*.85)
	pending=PackedVector3Array([origin-front*.21+right*w,origin+ahead+right*w,origin+ahead])

func _support(actor:CharacterBody3D,from:Vector3,to:Vector3)->Vector3:
	var district:=actor.get_parent()
	if not district or not district.has_method("foot"):return Vector3.INF
	var space:=actor.get_world_3d().direct_space_state
	if not _shape:
		var actual:CollisionShape3D=actor.capsule
		if not actual or not actual.shape is CapsuleShape3D:return Vector3.INF
		_shape=actual.shape.duplicate() as CapsuleShape3D
		# Keep the capsule clear of grazing terrain; terrain itself is checked
		# for actual walkable support in sub-stride intervals, including gaps.
		_shape.height=maxf(_shape.radius*2.,_shape.height-.09)
		_query.shape=_shape;_query.margin=.002
		_query.collision_mask=actor.collision_mask;_query.exclude=[actor.get_rid()]
	var road_edge:RefCounted=district.get("home_life")
	if not road_edge or not road_edge.has_method("_outside_lane"):return Vector3.INF
	var n:=maxi(1,ceili(Vector2(to.x-from.x,to.z-from.z).length()/SAMPLE))
	var last:=from
	for i in range(1,n+1):
		var p:=from.lerp(to,float(i)/n)
		if not outside(district,p):return Vector3.INF
		# Start at the actor's foot elevation, not the top of a crate, car or
		# building. Query live colliders; never make a detour on a roof.
		var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,last.y+.24,p.z),Vector3(p.x,last.y-.33,p.z),1)
		var hit:=space.intersect_ray(q);support_queries+=1
		if hit.is_empty() or (hit.normal as Vector3).y<.79:return Vector3.INF
		var f:Vector3=hit.position
		if absf(f.y-last.y)>.19 or not district.land.valid_visit_position(f):return Vector3.INF
		var center:=Vector3.UP*(_shape.height*.5+.070)
		_query.transform=Transform3D(Basis.IDENTITY,last+center);_query.motion=f-last
		var fractions:=space.cast_motion(_query)
		if fractions.size()!=2 or fractions[0]<.999:return Vector3.INF
		_query.transform.origin=f+center;_query.motion=Vector3.ZERO
		if not space.intersect_shape(_query,1).is_empty():return Vector3.INF
		last=f
	return last

func poll(actor:CharacterBody3D)->void:
	if pending.is_empty():return
	if origin.distance_squared_to(actor.global_position)>.13*.13:
		pending.clear();return
	var frame:=Engine.get_physics_frames()
	if frame==used_frame:return
	used_frame=frame
	var p:=_support(actor,origin if edge==0 else pending[edge-1],pending[edge])
	if not p.is_finite():
		pending.clear();return
	pending[edge]=p;edge+=1
	if edge==pending.size():
		along=pending;pending=PackedVector3Array();accepted+=1

func point(at:Vector3,goal:Vector3)->Vector3:
	# Locally validated corners use a tighter tolerance so a moving capsule
	# cannot cut right back into the obstruction.
	while not along.is_empty() and at.slide(Vector3.UP).distance_squared_to(along[0].slide(Vector3.UP))<.085*.085 and absf(at.y-along[0].y)<.30:
		along.remove_at(0)
	return goal if along.is_empty() else along[0]
