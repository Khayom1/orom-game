extends Node3D
## Set once on import hierarchy; no per-frame script, no transitions requiring alpha draws.
func _ready() -> void:
	for mesh in $Goods.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 42.0
		mesh.visibility_range_end_margin = 5.0
	if bool(get_viewport().get_meta(&"orom_ultra",false)):
		var shades:=MeshInstance3D.new()
		shades.name="VerandaProduceSunshades"
		shades.mesh=load("res://assets/panj_yozgand/shop/veranda_shades.res") as ArrayMesh
		shades.visibility_range_end=38.
		shades.visibility_range_end_margin=3.
		shades.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shades)
