extends RefCounted
## School gate → school-side verge of 377212635 → a local game crossing of
## РБ08 → north verge of 666756977. All 21 assigned pupils return toward
## Деҳбаланд. Geometry comes from the checked 78 m public approach, not
## household property, a straight private-lot shortcut or a surveyed crossing.
const XZ:=[Vector2(0.,0.),Vector2(3.469,-.510),Vector2(6.088,17.422),Vector2(7.070,24.102),Vector2(7.192,24.775),Vector2(10.482,32.396),Vector2(12.009,34.233),Vector2(27.329,53.993),Vector2(36.308,60.257),Vector2(38.174,61.589)]
const NEAR_CURB:=4
const FAR_CURB:=5
const LAST:=9
# 8.5 seconds covers the marked crossing at the students' normal pace.
# Don't ignore a fast player car merely because it is beyond 115 metres.
# A single narrow native query sees only loaded vehicle bodies; elapsed
# arrival is still per observed vehicle, not a radius-wide unconditional stop.
const WINDOW_S:=8.5
const SIGHT_M:=WINDOW_S*85.+12.
const HIT_CAP:=48
var _ground:={}
var _query:=PhysicsShapeQueryParameters3D.new()
var _last_poll:=-100.
var _previous:={}
var _last_clear:=-100.
var _pass:=false
var samples:=0
var held:=0
func clear()->void:
	_last_poll=-100.;_previous.clear();_last_clear=-100.;_pass=false
func path(d:Node3D,c:Node3D,first:int,last:int)->PackedVector3Array:
	# Strip checks every 2 m: fail closed rather than silently skipping an
	# unsupported stretch or allowing a body to walk straight over it.
	var key:=Vector2i(first,last)
	if _ground.has(key):return _ground[key]
	var result:=PackedVector3Array()
	for i in range(first,last+1):
		var end:Vector2=XZ[i]
		var start:Vector2=XZ[maxi(first,i-1)]
		var count:=maxi(1,ceili(start.distance_to(end)/2.))
		for j in range(1,count+1):
			var v:=start.lerp(end,float(j)/float(count))
			var f:Vector3=d.foot(c.school.to_global(Vector3(v.x,0,v.y)))
			if not f.is_finite():return PackedVector3Array()
			result.append(f)
	_ground[key]=result
	return result
func clear_to_cross(d:Node3D,c:Node3D,now:float)->bool:
	if now-_last_poll<.10:return _pass
	var aa:Vector2=XZ[NEAR_CURB];var bb:Vector2=XZ[FAR_CURB]
	var a:Vector3=c.school.to_global(Vector3(aa.x,0,aa.y));var b:Vector3=c.school.to_global(Vector3(bb.x,0,bb.y))
	var across:Vector3=(b-a).normalized();across.y=0.;across=across.normalized()
	var road:=Vector3(across.z,0.,-across.x)
	var center:Vector3=(a+b)*.5
	var height:float=d.land.visit_floor_at(center.x,center.z)
	if not _query.shape:
		var box:=BoxShape3D.new();box.size=Vector3(12.6,5.0,2.*SIGHT_M)
		_query.shape=box;_query.collision_mask=16
	_query.transform=Transform3D(Basis(across,Vector3.UP,-road),Vector3(center.x,height+1.5,center.z))
	var hits:=d.get_world_3d().direct_space_state.intersect_shape(_query,HIT_CAP)
	var fresh:={};var blocked:bool=hits.size()>=HIT_CAP
	for hit:Dictionary in hits:
		var body:=hit.collider as Node3D
		if not is_instance_valid(body):continue
		var key:=body.get_instance_id();var loc:=body.global_position;var z:float=(loc-center).dot(road)
		fresh[key]=loc
		if absf(z)<=5.8:blocked=true;continue
		var velocity:=Vector3.ZERO
		if body is RigidBody3D:velocity=body.linear_velocity
		elif _previous.has(key) and now-_last_poll<1.:
			velocity=(loc-Vector3(_previous[key]))/maxf(.01,now-_last_poll)
		else:
			# First sight of an animated traffic body has no reliable speed.
			blocked=true;continue
		if absf(z)-maxf(0.,-signf(z)*velocity.dot(road))*WINDOW_S<5.8:blocked=true
	_previous=fresh;_last_poll=now;samples+=1
	if blocked:_last_clear=-100.;held+=1
	elif _last_clear<0.:_last_clear=now
	_pass=not blocked and now-_last_clear>=.58
	return _pass
