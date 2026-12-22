extends Node3D
## One-time setup. The OROM village streamer still owns the lifetime of this lot.
func _ready() -> void:
	var interior := get_node_or_null("Visuals/inside") as GeometryInstance3D
	if interior:
		interior.visibility_range_end = 24.0
		interior.visibility_range_end_margin = 3.0
