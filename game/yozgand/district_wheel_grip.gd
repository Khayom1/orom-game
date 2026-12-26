extends RefCounted
## Measured in the wheelbase-centred visual datum from the actual premium skin.
## x/y/z centre, column normal tilt, leather centreline radius and section.
## Astra: WheelAndHorn/Cockpit Leather; Toyota: CorollaCabin/Cabin · leather;
## BMW: BMW_Chassis/Cabin | M Alcantara textile, including +.10685m mount.
## Skin is on the OUTER side of the leather. An inside-out palm can clear the
## stationary leather but intersects the rotating spoke at intermediate lock.
const COLUMN := {
	"opel_astra_g":[Vector3(-.36,.812,-.35),.36,.167,.018],
	"toyota_corolla_s_2012":[Vector3(-.36197,.86285,-.28908),.359,.16968,.016],
	"bmw_m5_cs":[Vector3(-.39513,.82019,-.28566),.3967,.16875,.021],
	"porsche_911_gt3_rs":[Vector3(-.351,.802,-.106),.3154,.157,.018],
}

static func apply(avatar:Node3D,car:RigidBody3D,steering:float) -> void:
	if not COLUMN.has(car.model_key):
		# Measured neutral grips are original to each traffic-derived cabin.
		# Where the original moving rim has been verified, feed it through
		# the hands in the actual direction of vehicle steering.
		var hands:Array=[]
		var n=preload("res://game/yozgand/district_nexia_player.gd")
		var r=preload("res://game/yozgand/district_rural_player.gd")
		if car.model_key==n.MODEL:hands=n.HANDS
		elif r.PROFILES.has(car.model_key):hands=r.PROFILES[car.model_key].hands
		if hands.size()==2:
			var datum:Vector3=car.get_visual_datum_local_m()
			var right:Vector3=car.to_global(datum+Vector3(hands[1]))
			var left:Vector3=car.to_global(datum+Vector3(hands[0]))
			var pivot:Node3D=car._art.get("source_steering")
			if is_instance_valid(pivot):
				var axis:Vector3=(pivot.get_parent_node_3d().global_basis*Vector3(pivot.get_meta("axis"))).normalized()
				var turn:=Basis(axis,clampf(-steering*3.,-.31,.31))
				right=pivot.global_position+turn*(right-pivot.global_position)
				left=pivot.global_position+turn*(left-pivot.global_position)
			avatar.set_driving_pose(right,left,1.,.72)
		return
	var profile:Array=COLUMN[car.model_key]
	var radius:float=profile[2];var leather:float=profile[3]
	# The steering linkage may rotate >360 degrees. Hands feed the circular
	# rim through, rather than crossing over and distorting shoulders.
	var roll:=clampf(-steering*3.0,-.31,.31)
	var basis:=Basis(Vector3.RIGHT,-float(profile[1]))*Basis(Vector3.BACK,roll)
	var frame:=car.global_transform*Transform3D(basis,car.get_visual_datum_local_m()+Vector3(profile[0]))
	var wrists:Array[Vector3]=[];var bases:Array[Basis]=[]
	for sign_x:float in [1.,-1.]:
		var radial:=Vector3(sign_x*.16,.112,0).normalized()
		wrists.append(frame*(radial*(radius+.048)+Vector3.BACK*.070))
		bases.append(frame.basis*Basis(Vector3.FORWARD,-radial,Vector3.FORWARD.cross(-radial)))
	avatar.set_driving_pose(wrists[0],wrists[1],1.,.72,bases,true,frame,Vector2(radius,leather),true)
