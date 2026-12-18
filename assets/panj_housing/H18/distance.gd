extends Node3D
## No per-frame script. The renderer culls the fitted interior independently.
const Glazing := preload("res://assets/panj_housing/H18/h18_glazing.gd")
const FittedFinish := preload("res://assets/panj_housing/H18/h18_fitted_finish.gd")

func _ready() -> void:
	for node in $Visual.find_children("*", "MeshInstance3D", true, false):
		var item := node as MeshInstance3D
		Glazing.apply(item)
		if "interior" in String(item.name).to_lower():
			item.visibility_range_end = 34.0
			item.visibility_range_end_margin = 3.0
	add_child(FittedFinish.build())
