extends Node3D
func _ready() -> void:
	for id in ["shell", "yard", "garden", "inside", "far"]:
		var mesh := get_node_or_null("Visuals/" + id) as GeometryInstance3D
		if mesh == null:
			continue
		match id:
			"inside": mesh.visibility_range_end = 25.
			"garden": mesh.visibility_range_end = 42.
			"far": mesh.visibility_range_begin = 57.
			_: mesh.visibility_range_end = 57.
