extends CharacterBody3D
## A network guest has a collision capsule and the same licensed articulated skin.
var avatar: Node3D
var state:="idle"
var route: Array[Vector3]=[]
var facing:=0.0
var seated:=false
func _ready() -> void:
	set_meta("network_proxy",true)
	collision_layer=4
	collision_mask=1|2|4|16
	floor_snap_length=0.4
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.74
	capsule.radius=0.29
	shape.shape=capsule
	shape.position.y=0.87
	add_child(shape)
