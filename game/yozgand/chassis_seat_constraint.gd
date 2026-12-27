extends RefCounted
## A visual/character socket, never a physics joint. Keep the visitor in its
## original scene tree (handset, UI and multiplayer retain the same paths).
## Under the chassis this node receives the *final* rigid-body transform;
## a physics-tick copy can instead leave the avatar a whole step behind.
var socket:RemoteTransform3D
var on_foot_basis:=Basis.IDENTITY

# Cushion/hip registration from the seated capture (metres). Recline the
# intact skeleton about its hip instead of shrinking the person or moving
# the feet to world-up. Rear coupe-style roofs need a distinct row fit.
static func frame(model:String,seat:int,cushion:Vector3,playable:=false)->Transform3D:
	var pitch:=deg_to_rad(20. if seat<2 else -22.)
	if model=="opel_astra_g" and seat==0:pitch=0. if playable else deg_to_rad(25.)
	if model=="bmw_m5_cs":pitch=deg_to_rad(14. if seat<2 else -12.)
	if model=="porsche_911_gt3_rs":pitch=deg_to_rad(31.)
	if model in ["uaz_452","izh_2715"]:pitch=0.
	if model=="toyota_corolla_s_2012":pitch=deg_to_rad(22. if seat<2 else -24.)
	var posture:=Basis(Vector3.RIGHT,pitch)
	var pivot:=Vector3(0,.591,.460)
	var origin:=cushion+Vector3(0,-.510,-.460)+pivot-posture*pivot
	# OEM Astra cushion, backrest and headrest are physically present. The
	# original reclined chair put the player's nape behind the pad. Register
	# this skin over the lower/front cushion while keeping the seat, headrest,
	# controls, driving camera, arms' lengths and pedal targets unchanged.
	if playable and model=="opel_astra_g" and seat==0:origin+=Vector3(0,-.061,-.100)
	# The rear Corolla seat is under the sloping C-pillar. Occupy the
	# front of its bench and compress the cushion, not the passenger mesh.
	if model in ["vaz_2107","mercedes_c_class_w202"]:origin+=Vector3(0,-.078,.02)
	if model=="daewoo_nexia":origin+=Vector3(0,-.108,.045)
	if model=="toyota_corolla_s_2012":
		origin+=Vector3(0,-.032,0) if seat<2 else Vector3(0,-.055,-.075)
	# The BMW's longer seat track lets the driver rest farther back on its
	# cushion. Unlike the rejected Opel/Corolla shift this is validated by
	# the original 65-angle BMW hand/steering intersection gate.
	if model=="bmw_m5_cs" and seat==0:origin+=Vector3(0,-.025,.12)
	return Transform3D(posture*Basis(Vector3.UP,PI),origin)

# Sole contact planes from vertical intersections of the real imported
# cabin floor meshes, in the unchanged wheelbase-centred art datum. The
# rear bench needs its own footwell, not the negative-pitch chair root.
static func foot_points(car:Node3D,seat:int,cushion:Vector3)->Array[Vector3]:
	if not car.has_method("get_visual_datum_local_m"):return []
	var model:String=str(car.model_key)
	var rural=preload("res://game/yozgand/district_rural_player.gd")
	if rural.PROFILES.has(model):
		var origin:Vector3=car.get_visual_datum_local_m()
		var f:Array=rural.PROFILES[model].feet
		return [origin+Vector3(f[0]),origin+Vector3(f[1])]
	var fore:=seat<2
	var floor_y:=0.
	var z:=0.
	match model:
		"opel_astra_g":floor_y=.255 if fore else .248;z=-.47 if seat==0 else -.48 if fore else .40
		"toyota_corolla_s_2012":floor_y=.365 if fore else .360;z=-.40 if seat==0 else -.48 if fore else .58
		"bmw_m5_cs":floor_y=.289 if fore else .225;z=-.53 if fore else .43
		"porsche_911_gt3_rs":floor_y=.29;z=-.52
		"daewoo_nexia":
			var datum:Vector3=car.get_visual_datum_local_m()
			var profile=preload("res://game/yozgand/district_nexia_player.gd")
			return [datum+profile.FEET[0],datum+profile.FEET[1]]
		_:return []
	var datum:Vector3=car.get_visual_datum_local_m()
	var side_shift:=signf(cushion.x)*.050 if model=="bmw_m5_cs" and not fore else 0.
	var spread:=.16 if seat==0 and model=="opel_astra_g" else .11
	var left_x:=cushion.x-spread+side_shift
	var right_x:=cushion.x+spread+side_shift
	var left_z:=z
	var right_z:=z
	if model=="toyota_corolla_s_2012":
		if seat==0:left_x-=.02;right_x-=.01
		elif seat==2:right_x-=.04;right_z-=.01
		elif seat==3:left_x+=.04;left_z-=.01
	return [Vector3(left_x,datum.y+floor_y,datum.z+left_z),
		Vector3(right_x,datum.y+floor_y,datum.z+right_z)]

static func foot_pitch(car:Node3D,seat:int)->float:
	match str(car.model_key):
		"opel_astra_g":return .12 if seat==0 else .14 if seat==1 else .10
		"toyota_corolla_s_2012":return .12 if seat==0 else .15 if seat==1 else .12
		"bmw_m5_cs":return .12 if seat<2 else .09
		"porsche_911_gt3_rs":return .20
	return 0.

static func foot_knee_bias(car:Node3D,seat:int)->Vector2:
	# Native calibrated knee directions: each knee follows its own footwell;
	# no steering wheel touch while palms retain the original steering IK.
	if seat==0 and str(car.model_key)=="opel_astra_g":return Vector2(-.73,.50)
	if seat==0 and str(car.model_key)=="toyota_corolla_s_2012":return Vector2(-.55,.35)
	return Vector2.ZERO

static func torso_bend(car:Node3D,seat:int)->Vector2:
	return Vector2(deg_to_rad(3.),deg_to_rad(-20.)) if seat==0 and str(car.model_key)=="opel_astra_g" else Vector2.ZERO

func attach(actor:CharacterBody3D,car:Node3D,cushion:Vector3,skin_frame:Transform3D)->void:
	on_foot_basis=actor.global_basis
	socket=RemoteTransform3D.new()
	socket.name="OccupiedCabinSocket";socket.position=cushion
	socket.use_global_coordinates=true;socket.update_scale=false
	car.add_child(socket)
	# Snap in the event tick too (including a paused or sleeping chassis).
	actor.global_transform=Transform3D(car.global_basis.orthonormalized(),car.to_global(cushion))
	actor.avatar.transform=Transform3D(skin_frame.basis,skin_frame.origin-cushion)
	if actor.avatar.has_method("set_cabin_feet"):
		var markers:Array=car.get_meta("district_seat_markers",[])
		for i:int in markers.size():
			if (car.get_visual_datum_local_m()+markers[i].position).distance_squared_to(cushion)<.000001:
				actor.avatar.set_cabin_feet(car,foot_points(car,i,cushion),foot_pitch(car,i),foot_knee_bias(car,i),torso_bend(car,i));break
	socket.remote_path=socket.get_path_to(actor)
	socket.force_update_cache()
	actor.reset_physics_interpolation()

func release(actor:CharacterBody3D)->void:
	if is_instance_valid(socket):
		socket.remote_path=NodePath("")
		socket.queue_free()
	socket=null
	if not is_instance_valid(actor):return
	if actor.is_inside_tree():
		actor.global_basis=on_foot_basis
	if is_instance_valid(actor.avatar):
		if actor.avatar.has_method("clear_cabin_feet"):actor.avatar.clear_cabin_feet()
		actor.avatar.transform=Transform3D(Basis(Vector3.UP,actor.yaw+PI),Vector3.ZERO)
	actor.reset_physics_interpolation()
