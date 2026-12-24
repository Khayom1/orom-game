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
static func frame(model:String,seat:int,cushion:Vector3)->Transform3D:
	var pitch:=deg_to_rad(20. if seat<2 else -22.)
	if model=="opel_astra_g" and seat==0:pitch=deg_to_rad(25.)
	if model=="bmw_m5_cs":pitch=deg_to_rad(14. if seat<2 else -12.)
	if model=="toyota_corolla_s_2012":pitch=deg_to_rad(22. if seat<2 else -24.)
	var posture:=Basis(Vector3.RIGHT,pitch)
	var pivot:=Vector3(0,.591,.460)
	var origin:=cushion+Vector3(0,-.510,-.460)+pivot-posture*pivot
	# The rear Corolla seat is under the sloping C-pillar. Occupy the
	# front of its bench and compress the cushion, not the passenger mesh.
	if model in ["vaz_2107","mercedes_c_class_w202"]:origin+=Vector3(0,-.078,.02)
	if model=="daewoo_nexia":origin+=Vector3(0,-.108,.045)
	if model=="toyota_corolla_s_2012":
		origin+=Vector3(0,-.032,0) if seat<2 else Vector3(0,-.055,-.075)
	return Transform3D(posture*Basis(Vector3.UP,PI),origin)

func attach(actor:CharacterBody3D,car:Node3D,cushion:Vector3,skin_frame:Transform3D)->void:
	on_foot_basis=actor.global_basis
	socket=RemoteTransform3D.new()
	socket.name="OccupiedCabinSocket";socket.position=cushion
	socket.use_global_coordinates=true;socket.update_scale=false
	car.add_child(socket)
	# Snap in the event tick too (including a paused or sleeping chassis).
	actor.global_transform=Transform3D(car.global_basis.orthonormalized(),car.to_global(cushion))
	actor.avatar.transform=Transform3D(skin_frame.basis,skin_frame.origin-cushion)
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
		actor.avatar.transform=Transform3D(Basis(Vector3.UP,actor.yaw+PI),Vector3.ZERO)
	actor.reset_physics_interpolation()
