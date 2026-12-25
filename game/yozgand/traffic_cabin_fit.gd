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

static func fit_taxi_passenger(chassis:Node3D,seat:Node3D,slot:int)->void:
 if not is_instance_valid(seat.rig):return
 var x:float=seat.position.x
 var z:float=seat.position.z
 # The authored Astra footwell actually has a 0.23-m top surface. The
 # rear row is behind the front seat back: tuck the shins into its clear
 # floor strip and keep all hands with their own lap, including slot 2.
 var front:=slot==0
 var foot_z:=z-(.470 if front else .225)
 var spread:=.105 if front else .086
 var lift:=.365
 limb(chassis,seat.rig,"L Thigh","L Calf","L Foot",Vector3(x-spread,lift,foot_z),Vector3(-.09,.85,-.78))
 limb(chassis,seat.rig,"R Thigh","R Calf","R Foot",Vector3(x+spread,lift,foot_z),Vector3(.09,.85,-.78))
 var wrist_y:float=seat.position.y+.180
 limb(chassis,seat.rig,"L UpperArm","L Forearm","L Hand",Vector3(x-.095,wrist_y,z-.175),Vector3(-.45,-.8,.1))
 limb(chassis,seat.rig,"R UpperArm","R Forearm","R Hand",Vector3(x+.095,wrist_y,z-.175),Vector3(.45,-.8,.1))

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
