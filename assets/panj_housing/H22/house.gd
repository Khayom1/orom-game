extends Node3D
## Standalone near/far geometry. Caller owns placement, streaming and binding.
func _ready() -> void:
	for mesh in $Visual.find_children("*","MeshInstance3D",true,false):
		var m := mesh as MeshInstance3D
		if m.name == &"Far":
			m.visibility_range_begin = 64.0
		elif m.name == &"Interior":
			m.visibility_range_end = 40.0
		else:
			m.visibility_range_end = 64.0
