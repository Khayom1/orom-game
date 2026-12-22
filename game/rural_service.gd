extends Node3D
## A counter uses the same reach/gaze/occlusion input path as doors and objects.
signal requested(site_id: String, actor: Node3D)
var site_id := ""
var service_kind := "bakery"
func _ready() -> void:
	add_to_group("orom_mechanism")
	set_meta("orom_kind","service")
func interaction_point() -> Vector3: return global_position+Vector3.UP*1.02
func action_for(_actor: Node3D) -> StringName: return &"service"
func use(actor: Node3D,kind: StringName) -> bool:
	if kind!=&"service" or actor==null or actor.global_position.distance_to(global_position)>2.3: return false
	requested.emit(site_id,actor)
	return true
