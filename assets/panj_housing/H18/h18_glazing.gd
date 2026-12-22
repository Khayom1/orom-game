extends RefCounted
## H18 imported shell only. Never mutates a packed/shared material or supplies
## a proxy outdoors. Two overrides replace existing surfaces, no extra mesh,
## viewport/screen reads, reflection probe, light, collider, or tick.
const PANE := preload("res://assets/panj_housing/H18/h18_glazing.gdshader")
const RETURN := preload("res://assets/panj_housing/H18/h18_window_return.gdshader")

static func apply(item: MeshInstance3D) -> void:
	if item.mesh == null or item.name != &"H18_shell":
		return
	var pane_slot := -1
	var wall_slot := -1
	var base_pane: StandardMaterial3D
	var base_wall: StandardMaterial3D
	for slot in item.mesh.get_surface_count():
		var base := item.mesh.surface_get_material(slot) as StandardMaterial3D
		if base == null or base.albedo_texture == null:
			continue
		if base.resource_name == "H18_glass":
			pane_slot = slot
			base_pane = base
		elif base.resource_name == "H18_plaster":
			wall_slot = slot
			base_wall = base
	# Match the original asset explicitly. An exporter changing the material
	# set should keep its own materials rather than treating an arbitrary face.
	if pane_slot < 0 or wall_slot < 0:
		return
	var pane := ShaderMaterial.new()
	pane.shader = PANE
	pane.set_shader_parameter("original_tint",base_pane.albedo_texture)
	item.set_surface_override_material(pane_slot,pane)
	var wall := ShaderMaterial.new()
	wall.shader = RETURN
	wall.set_shader_parameter("original_plaster",base_wall.albedo_texture)
	wall.set_shader_parameter("real_plaster_relief",preload("res://assets/yozgand_real/materials/lime_plaster.webp"))
	item.set_surface_override_material(wall_slot,wall)
	item.set_meta("H18WindowPass",{"glass":pane_slot,"plaster":wall_slot})
