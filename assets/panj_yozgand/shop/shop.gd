extends Node3D
## Set once on import hierarchy; no per-frame script, no transitions requiring alpha draws.
func _ready() -> void:
	for mesh in $Goods.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 42.0
		mesh.visibility_range_end_margin = 5.0
