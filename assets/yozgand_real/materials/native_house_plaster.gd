extends RefCounted
## Only the explicit, single-use plaster surfaces of five native authored homes.
## Never replace atlas/mixed surfaces or a surface with an existing normal map.
const MATERIAL=preload("native_house_plaster.gdshader")
const RELIEF=preload("lime_plaster.webp")
const ELIGIBLE:=["H05_plaster","H12_plaster","H17_plaster","H18_plaster","H39_plaster"]

static func apply(home:Node3D)->int:
	var count:=0
	for node:Node in home.find_children("*","MeshInstance3D",true,false):
		var m:=node as MeshInstance3D
		if m.mesh==null or "distant" in String(m.name).to_lower():continue
		for i in m.mesh.get_surface_count():
			var original:=m.get_active_material(i) as StandardMaterial3D
			if original==null or original.resource_name not in ELIGIBLE:continue
			if original.albedo_texture==null or original.normal_enabled or original.vertex_color_is_srgb:continue
			if original.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or original.metallic>.01:continue
			var finish:=ShaderMaterial.new()
			finish.resource_name=original.resource_name+" (metric relief)"
			finish.shader=MATERIAL
			finish.set_shader_parameter("authored_paint",original.albedo_texture)
			finish.set_shader_parameter("authored_color",original.albedo_color)
			finish.set_shader_parameter("use_vertex_pigment",original.vertex_color_use_as_albedo)
			finish.set_shader_parameter("authored_roughness",original.roughness)
			finish.set_shader_parameter("authored_specular",original.metallic_specular)
			finish.set_shader_parameter("relief",RELIEF)
			m.set_surface_override_material(i,finish)
			count+=1
	home.set_meta("native_plaster_surfaces",count)
	return count
