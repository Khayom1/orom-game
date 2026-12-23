extends RefCounted
## Preserve geometry, authored textures, alpha, collision and scene hierarchy.
static func apply(site:Node3D)->Dictionary:
 var counts:={"surfaces":0,"filtered":0,"glazing":0,"mineral":0,"timber":0,"metal":0}
 var cache:Dictionary={}
 for node in site.find_children("*","MeshInstance3D",true,false):
  var mesh:=node as MeshInstance3D
  if mesh.mesh==null or mesh.material_override!=null:continue
  for k in mesh.mesh.get_surface_count():
   var old:=mesh.get_active_material(k) as StandardMaterial3D
   if old==null:continue
   var nm:=String(old.resource_name).to_lower()
   var glaze:=nm in ["windowglass","thin clear window glass","sashglazing"] or nm.ends_with("_glass")
   var mineral:=nm.ends_with("_plaster") or nm.ends_with("_brick") or nm.ends_with("_facade") or nm.ends_with("_stone")
   var wood:=nm.ends_with("_wood") or nm=="oiled timber grain"
   var metal:=nm.ends_with("_metal") or nm=="patinated metal"
   var filter:=old.albedo_texture!=null and old.texture_filter in [BaseMaterial3D.TEXTURE_FILTER_LINEAR,BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS]
   var eligible:=glaze or ((mineral or wood or metal) and old.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED)
   if not filter and not eligible:continue
   var key:=old.get_instance_id()
   var art:StandardMaterial3D
   if cache.has(key):art=cache[key]
   else:
    art=old.duplicate() as StandardMaterial3D
    if filter:art.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    if glaze:
     if old.metallic_texture==null:art.metallic=0.
     art.metallic_specular=.50
     if old.roughness_texture==null:art.roughness=clampf(old.roughness,.085,.18)
    elif eligible:
     if old.normal_enabled and old.normal_texture!=null:art.normal_scale=old.normal_scale*1.055
     if old.roughness_texture==null:
      if nm.ends_with("_plaster") or nm.ends_with("_brick"):art.roughness=maxf(old.roughness,.75)
      elif wood:art.roughness=clampf(old.roughness,.42,.90)
      elif metal:art.roughness=clampf(old.roughness,.23,.88)
    cache[key]=art
   mesh.set_surface_override_material(k,art)
   counts.surfaces+=1
   counts.filtered+=int(filter)
   counts.glazing+=int(glaze)
   counts.mineral+=int(eligible and mineral)
   counts.timber+=int(eligible and wood)
   counts.metal+=int(eligible and metal)
 site.set_meta("regional_exterior_finish",counts)
 return counts
