extends Node3D
## One-time close-detail setup; village still owns the lot and its physics.
const Finish = preload("res://assets/panj_housing/H01/h01_room_details.gd")
func _ready() -> void:
	var interior := get_node_or_null("Visuals/inside") as MeshInstance3D
	if interior:
		interior.visibility_range_end = 24.0
		interior.visibility_range_end_margin = 3.0
		Finish.new().install(self,interior)
