extends Node3D
const FittedHandwork := preload("res://assets/panj_housing/H13/h13_handwork_finish.gd")

## One-time setup. The OROM village streamer still owns the lifetime of this lot.
func _ready() -> void:
	var interior := get_node_or_null("Visuals/inside") as GeometryInstance3D
	if interior:
		interior.visibility_range_end = 24.0
		interior.visibility_range_end_margin = 3.0
	add_child(FittedHandwork.build())
