extends RefCounted
## Source-fixed metric footwells and steering/rider positions. Fit the actual
## articulated resident or anonymous driver ONCE at near-shell admission.
## The shell and occupant share the same authoritative chassis; no physical
## seats, scaling, hidden limbs, extra renderers, animation or network state.
const DRIVER_GOALS:Dictionary={
 "opel_astra_g":[Vector3(-.49,.325,-.465),Vector3(-.235,.325,-.465),Vector3(-.500,.815,-.338),Vector3(-.220,.815,-.338)],
 "toyota_corolla_s_2012":[Vector3(-.47,.430,-.425),Vector3(-.225,.430,-.425),Vector3(-.480,.865,-.380),Vector3(-.205,.865,-.380)],
 "vaz_2107":[Vector3(-.525,.410,-.495),Vector3(-.345,.425,-.495),Vector3(-.488,.875,-.605),Vector3(-.210,.875,-.605)],
 "daewoo_nexia":[Vector3(-.535,.325,-.468),Vector3(-.282,.325,-.468),Vector3(-.542,.760,-.428),Vector3(-.276,.760,-.428)],
 "mercedes_sprinter":[Vector3(-.58,.830,-1.365),Vector3(-.325,.830,-1.365),Vector3(-.598,1.260,-1.423),Vector3(-.302,1.260,-1.423)],
 "mercedes_c_class_w202":[Vector3(-.492,.420,-.445),Vector3(-.254,.420,-.445),Vector3(-.504,.851,-.422),Vector3(-.246,.851,-.422)],
 "lada_niva":[Vector3(-.49,.510,-.465),Vector3(-.26,.510,-.465),Vector3(-.51,.998,-.25),Vector3(-.23,.998,-.25)]
}

static func fit_driver(chassis:Node3D,rig:Skeleton3D,model:String,service_capture:bool=false)->void:
 if not is_instance_valid(rig) or not DRIVER_GOALS.has(model):return
 var goals:Array=DRIVER_GOALS[model].duplicate()
 var household_holder:Node3D=null
 if model=="opel_astra_g" and not service_capture:
  var parent:Node=rig
  while parent!=null and parent!=chassis:
   if parent.has_meta(&"seated_resident"):
    household_holder=parent as Node3D;break
   parent=parent.get_parent()
  if is_instance_valid(household_holder):
   # Identical source cushion and backrest as the mirrored front passenger.
   # Move the anatomical hip in FRONT of the backrest, not inside the seat.
   var hip_idx:int=rig.find_bone("Bip01 Pelvis")
   if hip_idx>=0:
    var hip:Vector3=household_holder.to_local(rig.to_global(rig.get_bone_global_pose(hip_idx).origin))
    household_holder.basis=Basis(Vector3.UP,PI)
    var hip_target:=Vector3(-.36,.485,-.025 if household_holder.p.art=="F01M02" else -.065)
    household_holder.position=hip_target-household_holder.basis*hip
    var spine:int=rig.find_bone("Bip01 Spine")
    if spine>=0:
     var torso:Transform3D=rig.get_bone_global_pose(spine)
     torso.basis=Basis(Vector3.RIGHT,-.12)*torso.basis
     rig.set_bone_global_pose(spine,torso)
   # Use the source wheel center, inclination and rim, including the
   # traffic Astra's -37 mm shell registration.
   var wheel:=Transform3D(Basis(Vector3.RIGHT,-.36),Vector3(-.36,.812,-.350))
   for side:int in [0,1]:
    var radial:=Vector3(-.16 if side==0 else .16,.112,0).normalized()
    goals[2+side]=wheel*(radial*.215+Vector3.BACK*.070)
 # The two anonymous chair-capture rigs have thicker shoe/ankle extent
 # than the household meshes. Keep their actual soles in the same floor
 # band, instead of raising every household visibly off the carpet.
 if service_capture:
  var lift:=.045 if model=="toyota_corolla_s_2012" else .040
  goals[0]+=Vector3.UP*lift;goals[1]+=Vector3.UP*lift
 var niva:=model=="lada_niva"
 limb(chassis,rig,"L Thigh","L Calf","L Foot",goals[0],Vector3(-.14 if niva else -.16,.85,-.75 if niva else -.78))
 limb(chassis,rig,"R Thigh","R Calf","R Foot",goals[1],Vector3(.14 if niva else .16,.85,-.75 if niva else -.78))
 limb(chassis,rig,"L UpperArm","L Forearm","L Hand",goals[2],Vector3(-.65,-.72,.19))
 limb(chassis,rig,"R UpperArm","R Forearm","R Hand",goals[3],Vector3(.65,-.72,.19))
 if is_instance_valid(household_holder):
  var wheel_basis:=Basis(Vector3.RIGHT,-.36)
  for side:String in ["L","R"]:
   var radial:=Vector3(-.16 if side=="L" else .16,.112,0).normalized()
   var wrist:int=rig.find_bone("Bip01 "+side+" Hand")
   if wrist>=0:
    var pose:Transform3D=rig.get_bone_global_pose(wrist)
    var grip:Basis=wheel_basis*Basis(Vector3.FORWARD,-radial,Vector3.FORWARD.cross(-radial))
    pose.basis=(rig.global_basis.inverse()*chassis.global_basis*grip).orthonormalized()
    rig.set_bone_global_pose(wrist,pose)
   for digit:int in 5:
    for joint:int in 3:
     var name_:String="Bip01 %s Finger%d%s"%[side,digit,"" if joint==0 else str(joint)]
     var index:int=rig.find_bone(name_)
     if index<0:continue
     var angle:float=([.36,.55,.42] if digit==0 else [.60,1.10,.72])[joint]*.72
     var rest:Quaternion=rig.get_bone_rest(index).basis.get_rotation_quaternion()
     rig.set_bone_pose_rotation(index,rest*Quaternion(Vector3.BACK,angle))


static func fit_taxi_passenger(chassis:Node3D,seat:Node3D,slot:int)->void:
 if not is_instance_valid(seat.rig):return
 var x:float=seat.position.x
 var front:=slot==0
 # The old nominal Book anchors are used for door and queue logic, not
 # anatomical pelvis depth. Align the rig's actual pelvis to the measured
 # front cushion or rear bench and recline toward the actual backrest.
 var hip_index:int=seat.rig.find_bone("Bip01 Pelvis")
 if hip_index<0:return
 var hip_local:Vector3=seat.to_local(seat.rig.to_global(seat.rig.get_bone_global_pose(hip_index).origin))
 var pelvis:=Vector3(x,.465 if front else (.52 if int(seat.p.get("age",18))<18 else .495),-.085 if front else .795)
 var pitch:=.10 if front else .16
 seat.basis=Basis(Vector3.UP,PI)
 seat.position=pelvis-seat.basis*hip_local
 var spine:int=seat.rig.find_bone("Bip01 Spine")
 if spine>=0:
  var pose:Transform3D=seat.rig.get_bone_global_pose(spine)
  pose.basis=Basis(Vector3.RIGHT,-pitch)*pose.basis
  seat.rig.set_bone_global_pose(spine,pose)
 # Keep feet over the original front/rear footwell strip. Moving the
 # pelvis back must never drag shoes through the front seat or bench.
 var foot_z:=-.465 if front else .395
 var spread:=.105 if front else .086
 var lift:=.365
 limb(chassis,seat.rig,"L Thigh","L Calf","L Foot",Vector3(x-spread,lift,foot_z),Vector3(-.09,.85,-.78))
 limb(chassis,seat.rig,"R Thigh","R Calf","R Foot",Vector3(x+spread,lift,foot_z),Vector3(.09,.85,-.78))
 var wrist_y:float=pelvis.y+.105
 limb(chassis,seat.rig,"L UpperArm","L Forearm","L Hand",Vector3(x-.095,wrist_y,pelvis.z-.175),Vector3(-.45,-.8,.1))
 limb(chassis,seat.rig,"R UpperArm","R Forearm","R Hand",Vector3(x+.095,wrist_y,pelvis.z-.175),Vector3(.45,-.8,.1))

static func limb(chassis:Node3D,rig:Skeleton3D,a_name:String,b_name:String,c_name:String,goal:Vector3,pole_car:Vector3)->void:
 var a:=rig.find_bone("Bip01 "+a_name);var b:=rig.find_bone("Bip01 "+b_name);var c:=rig.find_bone("Bip01 "+c_name)
 if mini(a,mini(b,c))<0:return
 var upper:=rig.get_bone_global_pose(a);var bend:=rig.get_bone_global_pose(b);var tip:=rig.get_bone_global_pose(c)
 var target:=rig.to_local(chassis.to_global(goal))
 var direction:Vector3=(target-upper.origin).normalized()
 var pole:Vector3=(rig.global_basis.inverse()*chassis.global_basis*pole_car).normalized()
 var l1:=upper.origin.distance_to(bend.origin);var l2:=bend.origin.distance_to(tip.origin)
 if l1<.005 or l2<.005 or direction.is_zero_approx():return
 var d:=clampf(upper.origin.distance_to(target),absf(l1-l2)+.002,l1+l2-.002)
 var axis:Vector3=(pole-direction*pole.dot(direction)).normalized()
 if axis.is_zero_approx():axis=direction.cross(Vector3.UP).normalized()
 if axis.is_zero_approx():axis=Vector3.RIGHT
 var along:=(l1*l1-l2*l2+d*d)/(2.*d)
 var desired:Vector3=upper.origin+direction*along+axis*sqrt(maxf(l1*l1-along*along,0.))
 upper.basis=Basis(Quaternion((bend.origin-upper.origin).normalized(),(desired-upper.origin).normalized()))*upper.basis
 rig.set_bone_global_pose(a,upper)
 bend=rig.get_bone_global_pose(b)
 var adjusted:=rig.get_bone_global_pose(c)
 bend.basis=Basis(Quaternion((adjusted.origin-bend.origin).normalized(),(target-bend.origin).normalized()))*bend.basis
 rig.set_bone_global_pose(b,bend)
 adjusted=rig.get_bone_global_pose(c)
 adjusted.basis=tip.basis
 rig.set_bone_global_pose(c,adjusted)
