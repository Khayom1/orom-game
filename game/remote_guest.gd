extends CharacterBody3D
## A network guest has a collision capsule and the same licensed articulated skin.
const WaterMotion=preload("res://game/swim_motion.gd")
const WaterLayout=preload("res://game/rural_layout.gd")
var avatar: Node3D
var state:="idle"
var route: Array[Vector3]=[]
var facing:=0.0
var seated:=false
var swimming:=false
var in_water:=false
var swim_motion:=WaterMotion.new()
var collision_shape:CollisionShape3D
func _ready() -> void:
	set_meta("network_proxy",true)
	collision_layer=4
	collision_mask=1|2|4|16
	floor_snap_length=0.4
	collision_shape=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.74
	capsule.radius=0.29
	collision_shape.shape=capsule
	collision_shape.position.y=0.87
	add_child(collision_shape)

func prepare_network_swim(delta:float,active:bool) -> void:
	# The remote owner already solved movement and buoyancy. Reconstruct only
	# the bounded pose/collision blend from its existing swim flag and velocity.
	swimming=active
	var water:=WaterLayout.water_height(global_position.x,global_position.z)
	in_water=active or (is_finite(water) and global_position.y<water+.10 and WaterLayout.height(global_position.x,global_position.z)<water-.08)
	swim_motion.active=active
	swim_motion.in_water=in_water
	swim_motion.level=water
	swim_motion.bed=WaterLayout.height(global_position.x,global_position.z)
	swim_motion.depth=maxf(water-swim_motion.bed,0) if is_finite(water) else 0.0
	swim_motion.immersion=maxf(water-global_position.y,0) if is_finite(water) else 0.0
	swim_motion.advance(delta,Vector2(velocity.x,velocity.z).length())
	if avatar!=null:
		avatar.set_swimming(active)
		avatar.set_swim_motion(swim_motion.weight,swim_motion.glide)

func sync_swim_collision() -> void:
	var heading:float=avatar.rotation.y-PI if avatar!=null else facing
	collision_shape.transform=swim_motion.capsule_transform(1.74,heading)
