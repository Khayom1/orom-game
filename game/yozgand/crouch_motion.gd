extends RefCounted
## Local Solo posture. Collision height changes around the same feet origin;
## there is no separate movement mode, teleport, or new collision body.
const LOW_HEIGHT := 1.29
const DOWN_SECONDS := .28
const UP_SECONDS := .32
const PACE := .55

var wants_low := false
var amount := 0.0
var stand_blocked := false
var _retry := 0.0
var _standing := CapsuleShape3D.new()
var _probe := PhysicsShapeQueryParameters3D.new()

func weight()->float:
	return smoothstep(0.,1.,amount)

func lower()->bool:
	return wants_low or amount>0.

func reset()->void:
	wants_low=false
	amount=0.
	stand_blocked=false
	_retry=0.

func tick(body:CharacterBody3D,capsule:CapsuleShape3D,standing_height:float,dt:float)->void:
	if wants_low:
		amount=move_toward(amount,1.,dt/DOWN_SECONDS)
		stand_blocked=false
		_retry=0.
	elif amount>0.:
		_retry=maxf(0.,_retry-dt)
		if _retry<=0.:
			# Require all the space the original full capsule will occupy, not
			# just a ray. A small upward skin excludes the actual support floor.
			_standing.radius=capsule.radius
			_standing.height=standing_height
			_probe.shape=_standing
			_probe.collision_mask=body.collision_mask
			_probe.exclude=[body.get_rid()]
			_probe.transform=Transform3D(Basis.IDENTITY,body.global_position+Vector3.UP*(standing_height*.5+.018))
			stand_blocked=not body.get_world_3d().direct_space_state.intersect_shape(_probe,1).is_empty()
			if stand_blocked:
				_retry=.075
			else:
				amount=move_toward(amount,0.,dt/UP_SECONDS)
	if not lower():stand_blocked=false
	var h:=lerpf(standing_height,LOW_HEIGHT,weight())
	if not is_equal_approx(capsule.height,h):capsule.height=h

static func apply_pose(avatar:Node3D,rig:Skeleton3D,bones:Dictionary,w:float)->void:
	if w<=.0001:return
	var pelvis:int=bones.get("Pelvis",-1)
	if pelvis<0:return
	# Reuse the installed walk/stroll trajectory at this exact animation
	# frame. The ankles follow the authored stance/swing (and existing floor
	# IK); the shortened leg silhouette comes solely from bent joint rotations.
	var original:Array[Transform3D]=[]
	for side in ["L","R"]:
		var foot:int=bones.get(side+" Foot",-1)
		if foot<0:return
		original.append(rig.get_bone_global_pose(foot))
	var world_to_rig:=rig.global_basis.inverse()
	var forward:Vector3=(world_to_rig*avatar.global_basis.z).normalized()
	var up:Vector3=(world_to_rig*Vector3.UP).normalized()
	var hip:=rig.get_bone_global_pose(pelvis)
	hip.origin-=up*(.435*w)+forward*(.044*w)
	rig.set_bone_global_pose(pelvis,hip)
	var spine:int=bones.get("Spine",-1)
	if spine>=0:
		var chest:=rig.get_bone_global_pose(spine)
		chest.basis=Basis(up.cross(forward).normalized(),.29*w)*chest.basis
		rig.set_bone_global_pose(spine,chest)
	for i in 2:_fit_leg(rig,bones,"L" if i==0 else "R",original[i],forward)

static func _fit_leg(rig:Skeleton3D,bones:Dictionary,side:String,target:Transform3D,pole:Vector3)->void:
	var upper:int=bones.get(side+" Thigh",-1)
	var lower:int=bones.get(side+" Calf",-1)
	var foot:int=bones.get(side+" Foot",-1)
	if upper<0 or lower<0 or foot<0:return
	var hip:=rig.get_bone_global_pose(upper)
	var knee:=rig.get_bone_global_pose(lower)
	var ankle:=rig.get_bone_global_pose(foot)
	var a:=hip.origin.distance_to(knee.origin)
	var b:=knee.origin.distance_to(ankle.origin)
	var delta:=target.origin-hip.origin
	if a<.09 or b<.09 or delta.length_squared()<.0001:return
	var dir:=delta.normalized()
	var dist:=clampf(delta.length(),absf(a-b)+.002,a+b-.002)
	var along:=(a*a-b*b+dist*dist)/(2.*dist)
	var bend:=(pole-dir*pole.dot(dir)).normalized()
	var elbow:=hip.origin+dir*along+bend*sqrt(maxf(0.,a*a-along*along))
	hip.basis=Basis(Quaternion((knee.origin-hip.origin).normalized(),(elbow-hip.origin).normalized()))*hip.basis
	rig.set_bone_global_pose(upper,hip)
	knee=rig.get_bone_global_pose(lower)
	ankle=rig.get_bone_global_pose(foot)
	knee.basis=Basis(Quaternion((ankle.origin-knee.origin).normalized(),(hip.origin+dir*dist-knee.origin).normalized()))*knee.basis
	rig.set_bone_global_pose(lower,knee)
	ankle=rig.get_bone_global_pose(foot)
	ankle.basis=target.basis
	rig.set_bone_global_pose(foot,ankle)
