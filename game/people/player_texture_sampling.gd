extends RefCounted
## Character torso, jacket and sleeves are routinely seen at extreme grazing
## angles in first person. Retain the shipped texture and its full mip chain;
## use anisotropic sampling on those two views only, never all distant NPCs.
## Caller owns this cache for one player rig. No deformation or scene edits.
static func apply(mesh:MeshInstance3D,materials:Dictionary)->void:
	if mesh.mesh==null or mesh.material_override!=null:return
	for slot in mesh.mesh.get_surface_count():
		var before:=mesh.get_active_material(slot) as BaseMaterial3D
		if before==null or before.albedo_texture==null:continue
		if before.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:continue
		if not materials.has(before):
			var improved:=before.duplicate(false) as BaseMaterial3D
			improved.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			materials[before]=improved
		mesh.set_surface_override_material(slot,materials[before])
