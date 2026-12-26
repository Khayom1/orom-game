extends RefCounted
## Production placement probe, run only at fresh LAN mount or room recovery.
## Test native collision and geometry before a destination is exposed to users.
const MASK:=1|2|4|8|16
const FOOT_FLOAT:=0.10
const STEP:=0.72
const LIMIT:=192
const DIRS:=[Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]
# South/east-side road first. The old (0,-2.4) goes through a closed exterior.
const OFFSETS:=[Vector2(0,2.8),Vector2(2.8,0),Vector2(-2.8,0),Vector2(3,2.8),Vector2(-3,2.8),Vector2(0,5.2),Vector2(4.5,3.7),Vector2(-4.5,3.7)]
var space:PhysicsDirectSpaceState3D
var world:Node3D
var exclude:Array[RID]=[]
var capsule:=CapsuleShape3D.new()

func setup(land:Node3D,ignored:Array[RID]=[])->void:
	world=land
	space=world.get_world_3d().direct_space_state
	exclude=ignored
	capsule.radius=.29
	capsule.height=1.74

func _allowed(p:Vector3)->bool:
	if not p.is_finite():return false
	return not world.has_method("valid_visit_position") or world.valid_visit_position(p)

func _cast(from:Vector3,to:Vector3)->Dictionary:
	var params:=PhysicsRayQueryParameters3D.create(from,to,MASK,exclude)
	return space.intersect_ray(params)

func _body_at(foot:Vector3)->PhysicsShapeQueryParameters3D:
	var body:=PhysicsShapeQueryParameters3D.new()
	body.shape=capsule
	body.collision_mask=MASK
	body.exclude=exclude
	body.transform.origin=foot+Vector3.UP*.89
	return body

func _fits(foot:Vector3)->bool:
	return _allowed(foot) and space.intersect_shape(_body_at(foot),1).is_empty()

func open_air(foot:Vector3)->bool:
	return _cast(foot+Vector3.UP*1.32,foot+Vector3.UP*24.).is_empty()

func _sample_ground(p:Vector3,above:float,below:float)->Vector3:
	if not _allowed(p):return Vector3.INF
	var ground:=_cast(p+Vector3.UP*above,p-Vector3.UP*below)
	if ground.is_empty() or ground.normal.y<.72:return Vector3.INF
	return ground.position+Vector3.UP*FOOT_FLOAT

func _walk(a:Vector3,offset:Vector2)->Vector3:
	var to:=_sample_ground(a+Vector3(offset.x,0.,offset.y),.48,.73)
	if not to.is_finite() or absf(a.y-to.y)>.41 or not _fits(to):return Vector3.INF
	var probe:=_body_at(a)
	probe.motion=to-a
	var move:=space.cast_motion(probe)
	if move.size()!=2 or move[0]<.995:return Vector3.INF
	return to

func _open_lane(at:Vector3,metres:int)->bool:
	var viable:=0
	for d:Vector2i in DIRS:
		var p:=at
		var step:=Vector2(d).normalized()*STEP
		for _i in metres:
			p=_walk(p,step)
			if not p.is_finite() or not open_air(p):break
		if p.is_finite() and open_air(p):
			viable+=1
			# Not a one-way dead-end spawn next to a wall/ditch.
			if viable>=2:return true
	return false

func outdoor(reference:Vector3,host_start:Vector3,slot:=1)->Vector3:
	var offsets:=OFFSETS if slot!=2 else [Vector2(0,5.6),Vector2(4.6,4.9),Vector2(-4.6,4.9),Vector2(0,8.4)]
	for offset:Vector2 in offsets:
		var p:=_outdoor_candidate(reference,offset,host_start)
		if p.is_finite():return p
	# Deterministic narrow ring fallback; no arbitrary teleports deep in map.
	for radius in [5.5,8.0,12.0,17.0,24.0]:
		for d:Vector2i in DIRS:
			var p:=_outdoor_candidate(reference,Vector2(d).normalized()*float(radius),host_start)
			if p.is_finite():return p
	return Vector3.INF

func _outdoor_candidate(reference:Vector3,offset:Vector2,host_start:Vector3)->Vector3:
	var coarse:=reference+Vector3(offset.x,0.,offset.y)
	if world.has_method("visit_floor_at"):
		coarse.y=float(world.visit_floor_at(coarse.x,coarse.z))+.05
	var p:=_sample_ground(coarse,1.0,1.25)
	if not p.is_finite() or absf(coarse.y-p.y)>.49 or p.distance_squared_to(host_start)<3.06:return Vector3.INF
	return p if _fits(p) and open_air(p) and _open_lane(p,3) else Vector3.INF

## Explicit "unstuck" only: local open ground, a clear standing capsule and
## the entire ten-metre vertical fall corridor. No arbitrary map teleport.
func recovery_floor(reference:Vector3,last_safe:Vector3,water_at:Callable)->Vector3:
	for base in [reference,last_safe]:
		if not base.is_finite():continue
		# The previous safe position is only a nearby fallback, not fast travel.
		if reference.is_finite() and Vector2(reference.x-base.x,reference.z-base.z).length()>35.:continue
		var own:=_recovery_candidate(base,Vector2.ZERO,water_at)
		if own.is_finite():return own
		for radius in [2.8,5.5,8.,12.,17.,24.]:
			for d:Vector2i in DIRS:
				var p:=_recovery_candidate(base,Vector2(d).normalized()*float(radius),water_at)
				if p.is_finite():return p
	return Vector3.INF

func _recovery_candidate(reference:Vector3,offset:Vector2,water_at:Callable)->Vector3:
	var coarse:=reference+Vector3(offset.x,0.,offset.y)
	if not world.has_method("visit_floor_at"):return Vector3.INF
	coarse.y=float(world.visit_floor_at(coarse.x,coarse.z))+.05
	if not coarse.is_finite() or not _allowed(coarse):return Vector3.INF
	var p:=_sample_ground(coarse,.75,1.20)
	if not p.is_finite() or absf(coarse.y-p.y)>.45:return Vector3.INF
	if water_at.is_valid():
		var surface:=float(water_at.call(p.x,p.z))
		if is_finite(surface) and surface>=p.y-.10:return Vector3.INF
	if not _fits(p) or not open_air(p):return Vector3.INF
	var above:=p+Vector3.UP*10.
	if not _allowed(above) or not _fits(above):return Vector3.INF
	var q:=_body_at(above)
	q.motion=Vector3.DOWN*10.
	var moved:=space.cast_motion(q)
	if moved.size()!=2 or moved[0]<.995:return Vector3.INF
	return p if _open_lane(p,3) else Vector3.INF

func can_restore(at:Vector3,water_height:float=-INF)->bool:
	if not _fits(at):return false
	var support:=_sample_ground(at,.20,2.8)
	if not support.is_finite():
		# Derive swimming safety from current real terrain/water, never a wire
		# flag. The current primary district doesn't provide swim water.
		if not is_finite(water_height) or at.y>=water_height or at.y<=water_height-4. or not open_air(at):return false
		for d:Vector2i in DIRS:
			var across:=Vector2(d).normalized()
			var q:=_body_at(at)
			q.motion=Vector3(across.x,0.,across.y)*1.6
			var result:=space.cast_motion(q)
			if result.size()==2 and result[0]>=.995:return true
		return false
	# Most saves are open fields/roads. Fast route check first.
	if open_air(support) and _open_lane(support,3):return true
	# An indoor destination is allowed if the native player's capsule can
	# actually walk out. Preserve the original coordinates/yaw when accepted.
	# Bounded lattice permits hallway turns and stair landings, while testing
	# actual wall sweeps prevents a diagonal from crossing sealed geometry.
	var start:=support
	var queue:Array[Vector3]=[start]
	var seen:Dictionary={_key(start,start):true}
	var index:=0
	while index<queue.size() and index<LIMIT:
		var a:=queue[index]
		index+=1
		if index>1 and a.distance_squared_to(start)>=2.25 and open_air(a) and _open_lane(a,2):return true
		for d:Vector2i in DIRS:
			var want:=a+Vector3(d.x*STEP,0.,d.y*STEP)
			if Vector2(want.x-start.x,want.z-start.z).length_squared()>17.*17.:continue
			# Cache before expensive probes; alternate heights are retained.
			if seen.has(_key(want,start)):continue
			var next:=_walk(a,Vector2(d)*STEP)
			if not next.is_finite():continue
			var key:=_key(next,start)
			if seen.has(key):continue
			seen[key]=true
			queue.append(next)
			if queue.size()>=LIMIT:break
		if queue.size()>=LIMIT:
			# No more expansion; still inspect pending points for an exit.
			for j in range(index,queue.size()):
				var p:=queue[j]
				if p.distance_squared_to(start)>=2.25 and open_air(p) and _open_lane(p,2):return true
			return false
	return false

func _key(at:Vector3,start:Vector3)->Vector3i:
	return Vector3i(roundi((at.x-start.x)/STEP),roundi((at.y-start.y)/.32),roundi((at.z-start.z)/STEP))
