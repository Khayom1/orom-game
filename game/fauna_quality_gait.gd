extends RefCounted
## Four-beat distance-driven gait. Contact targets are world-space, supported
## by the actual collider, and never move the CharacterBody or persistent row.
## Two retained leg bones reach a virtual sole point; no rig/schema expansion.
const FEET := ["front_L", "rear_L", "front_R", "rear_R"]
const REST_SOLES := [Vector3(-.185,.003,-.413), Vector3(-.185,.003,.407), Vector3(.185,.003,-.413), Vector3(.185,.003,.407)]
const OFFSETS := [.25, 0.0, .75, .5]
const STRIDE := .66
const DUTY := .68
var body:CharacterBody3D
var rig:Skeleton3D
var model:Node3D
var feet:Array[Dictionary]=[]
var phase:=0.0
var _last_distance:=0.0
var _sample_timer:=0.0
var _pitch:=0.0
var _roll:=0.0
var _lowering:=0.0
var _model_origin:=Vector3.ZERO
var _model_basis:=Basis.IDENTITY
var _ready_contact:=false
var ray_queries:=0
var solve_count:=0
var touchdown_count:=0
var solve_usec:=0
var solve_usec_max:=0
var unreachable_max_m:=0.0
var _was_moving:=false
var pose_calls:=0
var contact_resets:=0
var rejected_landings:=0

func setup(animal:CharacterBody3D,skeleton:Skeleton3D,visual:Node3D,bones:Dictionary) -> void:
	body=animal;rig=skeleton;model=visual
	_model_origin=model.position;_model_basis=model.basis
	phase=fposmod(float(body.record.get("phase",0.0))*.17,1.0)
	for i in FEET.size():
		var key:String=FEET[i]
		if not bones.has(key+"_upper") or not bones.has(key+"_lower"):continue
		var lower:int=bones[key+"_lower"]
		var rest:=rig.get_bone_global_rest(lower)
		var sole:Vector3=REST_SOLES[i]
		var rest_inverse:=rest.affine_inverse()
		var corners:Array[Vector3]=[]
		for dz in [-.064,.064]:
			for dx in [-.040,.040]:corners.append(rest_inverse*(sole+Vector3(dx,0,dz)))
		feet.append({"key":key,"upper":bones[key+"_upper"],"lower":lower,
			"rest":sole,"local":rest_inverse*sole,"corners":corners,"offset":OFFSETS[i],
			"anchor":Vector3.ZERO,"start":Vector3.ZERO,"end":Vector3.ZERO,
			"target":Vector3.ZERO,"normal":Vector3.UP,"ground_normal":Vector3.UP,"ground":Vector3.ZERO,
			"supported":false,"stance":true,"last_phase":0.0,"swing":false,"swing_t":0.0})

func invalidate_contacts() -> void:
	# A hidden or unsupported animal may have moved since its last evaluated
	# pose. Preserve the gait phase, but reacquire real support before locking
	# any foot again; never pull a leg toward a stale world-space anchor.
	_ready_contact=false;_was_moving=false;_sample_timer=0.0
	for foot:Dictionary in feet:foot.swing=false;foot.swing_t=0.0
	contact_resets+=1

func _support(at:Vector3) -> Dictionary:
	if not body.is_inside_tree():return {}
	# Mask1 is actual ground/building support. Animals/people/cars are not
	# treated as terrain. The ray begins below the pasture refuge roof.
	var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.62,at-Vector3.UP*.95,1)
	ray_queries+=1
	var hit:=body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.dot(Vector3.UP)<.64:return {}
	return hit

func _nominal(foot:Dictionary) -> Vector3:
	return body.global_transform*Vector3(foot.rest.x,.003,foot.rest.z)

func _ground_at(at:Vector3) -> Dictionary:
	var hit:=_support(at)
	if hit.is_empty():return {}
	return {"position":hit.position+Vector3.UP*.004,"normal":hit.normal}

func pose(delta:float,speed:float,distance:float,observer_distance:float) -> void:
	if feet.size()!=4:return
	pose_calls+=1
	var started:=Time.get_ticks_usec()
	var unobserved_distance:=distance-_last_distance
	# Mid-distance poses are deliberately less frequent. Ordinary flee travel
	# at2.2m/s can exceed .25m between them; distinguish that elapsed travel
	# from a large discontinuity. Hidden/support transitions also invalidate
	# explicitly, and the capped allowance never carries a stale long stride.
	var continuous_travel:=maxf(.25,minf(STRIDE*.75,2.2*delta*1.4+.05))
	if unobserved_distance>continuous_travel:invalidate_contacts()
	# Hidden travel is already applied to the real capsule. Do not consume it
	# in a newly acquired visible swing or synthesize a one-frame touchdown.
	var advance:=0.0 if not _ready_contact else maxf(unobserved_distance,0.0)
	_last_distance=distance
	phase=fposmod(phase+advance/STRIDE,1.0)
	_sample_timer-=delta
	if _sample_timer<=0.0:
		_sample_timer=.10 if observer_distance<18.0 else (.28 if observer_distance<36.0 else .50)
		for foot:Dictionary in feet:
			var hit:=_support(_nominal(foot))
			foot.supported=not hit.is_empty()
			if foot.supported:foot.ground=hit.position;foot.ground_normal=hit.normal
	# Art-only views without a collider retain their authored rest pose. A
	# missing collider must not project feet onto a guessed Layout altitude.
	var support_count:=0
	for foot:Dictionary in feet:support_count+=int(foot.supported)
	if support_count<4:
		if _ready_contact:invalidate_contacts()
		# reset_bone_poses already restored the limbs. Keep the visual root in
		# the matching rest frame until four measured supports are available.
		model.basis=_model_basis;model.position=_model_origin
		_pitch=0.0;_roll=0.0;_lowering=0.0
		return
	var front:float=(feet[0].ground.y+feet[2].ground.y)*.5
	var rear:float=(feet[1].ground.y+feet[3].ground.y)*.5
	var left:float=(feet[0].ground.y+feet[1].ground.y)*.5
	var right:float=(feet[2].ground.y+feet[3].ground.y)*.5
	var blend:=1.0-exp(-delta*9.0)
	_pitch=lerpf(_pitch,clampf(atan2(front-rear,.82),-.38,.38),blend)
	_roll=lerpf(_roll,clampf(atan2(right-left,.37),-.32,.32),blend)
	# Slight weight transfer allows the retained straight rest legs to reach
	# fore/aft stance without stretching bones or sliding the locked target.
	var moving:=clampf(speed/.65,0.0,1.0)
	_lowering=lerpf(_lowering,-.055*moving,blend)
	model.basis=Basis(Vector3.FORWARD,-_roll)*Basis(Vector3.RIGHT,_pitch)*_model_basis
	model.position=_model_origin+Vector3.UP*_lowering
	var forward:Vector3=-body.global_basis.z
	if not _ready_contact:
		for foot:Dictionary in feet:
			var at:Vector3=foot.ground+Vector3.UP*.004
			foot.anchor=at;foot.start=at;foot.end=at;foot.target=at
			foot.normal=foot.ground_normal
			foot.swing=false;foot.swing_t=0.0
		_ready_contact=true
	for foot:Dictionary in feet:
		var local_phase:float=fposmod(phase+float(foot.offset),1.0)
		var stance:=true
		if speed<.035:
			# Finish a small visible settling step instead of freezing an airborne
			# hoof, then remain completely still while the animal is resting.
			var home:Vector3=foot.ground+Vector3.UP*.004
			if _was_moving:foot.anchor=foot.target
			var gap:Vector3=home-foot.anchor
			foot.anchor=foot.anchor.move_toward(home,delta*.65)
			foot.target=foot.anchor+Vector3.UP*minf(.035,gap.length()*.20)
			foot.normal=foot.ground_normal
			foot.start=foot.anchor;foot.end=foot.anchor;foot.swing=false;foot.swing_t=0.0
			stance=gap.length()<.04
		else:
			var behind:float=(_nominal(foot)-Vector3(foot.anchor)).dot(forward)
			var requested:bool=local_phase>=DUTY and (float(foot.last_phase)<DUTY or not _was_moving)
			var started_swing:=false
			# A short first step or a sharp turn can exhaust reach before the
			# regular gait phase. Lift and replant that foot; never drag its lock.
			if not foot.swing and (requested or behind>STRIDE*DUTY*.47):
				var swing_seconds:float=(1.0-DUTY)*STRIDE/maxf(speed,.20)
				var travel:=Vector3(body.velocity.x,0,body.velocity.z)*swing_seconds
				var landing:=_ground_at(_nominal(foot)+travel+forward*(STRIDE*DUTY*.48))
				if landing.is_empty():landing=_ground_at(_nominal(foot))
				if not landing.is_empty():
					foot.swing=true;foot.swing_t=0.0
					foot.start=foot.anchor;foot.end=landing.position
					started_swing=true
			if foot.swing:
				# This landing was planned from the current capsule. Travel that
				# happened before lift-off belongs to stance, not the new swing.
				var swing_advance:=0.0 if started_swing else advance
				foot.swing_t=minf(1.0,float(foot.swing_t)+swing_advance/(STRIDE*(1.0-DUTY)))
				var t:float=foot.swing_t;var eased:float=t*t*(3.0-2.0*t)
				foot.target=foot.start.lerp(foot.end,eased)+Vector3.UP*sin(PI*t)*(.075 if speed<1.3 else .12)
				stance=false
				if t>=1.0:
					var contact:=_ground_at(foot.end)
					if contact.is_empty():
						# A changing collider/ledge can disappear after planning. Keep
						# this airborne target unplanted and reacquire next pose.
						_ready_contact=false;_sample_timer=0.0;rejected_landings+=1
						foot.swing=false
					else:
						foot.anchor=contact.position;foot.normal=contact.normal
						foot.target=foot.anchor;foot.swing=false;stance=true
						touchdown_count+=1
						if body.manager!=null and body.manager.has_method("hoof_contact"):
							body.manager.hoof_contact(str(body.record.id),foot.anchor,speed)
			else:foot.target=foot.anchor
		foot.stance=stance;foot.last_phase=local_phase
		_solve(foot,foot.target)
		# There is no independent ankle bone in the retained15-bone rig. Use
		# the lower toe's actual sole plane to keep a rolling toe above ground.
		# The second bounded solve compensates the lower leg's toe/heel tilt.
		if stance:
			var pose_now:=rig.global_transform*rig.get_bone_global_pose(int(foot.lower))
			var lowest:=INF
			for corner:Vector3 in foot.corners:
				var world:Vector3=pose_now*corner
				lowest=minf(lowest,(world-foot.anchor).dot(foot.normal))
			if lowest<-.001:_solve(foot,foot.target+Vector3.UP*minf(-lowest,.075))
	var usec:=Time.get_ticks_usec()-started
	solve_usec+=usec;solve_usec_max=maxi(solve_usec_max,usec)
	_was_moving=speed>=.035

func _solve(foot:Dictionary,world_target:Vector3) -> void:
	var upper:int=foot.upper;var lower:int=foot.lower
	var hip:=rig.get_bone_global_pose(upper)
	var knee:=rig.get_bone_global_pose(lower)
	var end:Vector3=knee*Vector3(foot.local)
	var length_a:=hip.origin.distance_to(knee.origin)
	var length_b:=knee.origin.distance_to(end)
	var target:Vector3=rig.global_transform.affine_inverse()*world_target
	var offset:=target-hip.origin
	if length_a<.001 or length_b<.001 or offset.length_squared()<.000001:return
	unreachable_max_m=maxf(unreachable_max_m,offset.length()-(length_a+length_b-.001))
	var distance:=clampf(offset.length(),absf(length_a-length_b)+.001,length_a+length_b-.001)
	var direction:=offset.normalized()
	var pole:Vector3=rig.global_basis.inverse()*body.global_basis.z
	var perpendicular:Vector3=(pole-direction*pole.dot(direction)).normalized()
	if perpendicular.length_squared()<.5:perpendicular=Vector3.RIGHT
	var along:float=(length_a*length_a-length_b*length_b+distance*distance)/(2.0*distance)
	var bend:Vector3=hip.origin+direction*along+perpendicular*sqrt(maxf(length_a*length_a-along*along,0.0))
	hip.basis=Basis(Quaternion((knee.origin-hip.origin).normalized(),(bend-hip.origin).normalized()))*hip.basis
	rig.set_bone_global_pose(upper,hip)
	knee=rig.get_bone_global_pose(lower);end=knee*Vector3(foot.local)
	knee.basis=Basis(Quaternion((end-knee.origin).normalized(),(target-knee.origin).normalized()))*knee.basis
	rig.set_bone_global_pose(lower,knee);solve_count+=1

func foot_positions() -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for foot:Dictionary in feet:
		result.append({"key":foot.key,"position":rig.global_transform*rig.get_bone_global_pose(int(foot.lower))*Vector3(foot.local),
			"target":foot.target,"anchor":foot.anchor,"stance":foot.stance,"supported":foot.supported,"normal":foot.normal})
	return result

func diagnostics() -> Dictionary:
	return {"contacts":_ready_contact,"phase":phase,"rays":ray_queries,"solves":solve_count,
		"pose_calls":pose_calls,"contact_resets":contact_resets,"rejected_landings":rejected_landings,
		"touchdowns":touchdown_count,"solve_usec":solve_usec,"solve_usec_max":solve_usec_max,
		"pitch":_pitch,"roll":_roll,"lowering":_lowering,"unreachable_max_m":unreachable_max_m}
