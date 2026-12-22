extends Node3D

func _ready() -> void:
	for piece in $Art.find_children("*", "MeshInstance3D", true, false):
		if piece.name == "Detail":
			piece.visibility_range_end = 38.0
			piece.visibility_range_end_margin = 3.0
