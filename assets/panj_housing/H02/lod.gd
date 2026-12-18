extends Node3D

func _ready() -> void:
	for prefix in ["house", "interior", "yard", "distant"]:
		for child in get_node(prefix).find_children("*", "MeshInstance3D", true, false):
			var instance := child as MeshInstance3D
			instance.visibility_range_begin = 48.0 if prefix == "distant" else 0.0
			instance.visibility_range_end = 0.0 if prefix == "distant" else (29.0 if prefix == "interior" else 48.0)
