extends Node3D
## No per-frame script. The renderer culls the fitted interior independently.
func _ready() -> void:
 for node in $Visual.find_children("*", "MeshInstance3D", true, false):
  var item := node as MeshInstance3D
  if "interior" in String(item.name).to_lower():
   item.visibility_range_end = 34.0
   item.visibility_range_end_margin = 3.0
