extends Node3D
## Consult furniture only culls at distance. Parcel collision remains available.
func _ready() -> void:
	var furnishings := get_node_or_null("Visuals/inside") as GeometryInstance3D
	if furnishings:
		furnishings.visibility_range_end = 25.0
		furnishings.visibility_range_end_margin = 4.0
