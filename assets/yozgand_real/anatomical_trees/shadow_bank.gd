extends RefCounted
## Genuine source-tree directional depth projection, never visible art.
## A finite 48-direction source atlas is valid only for the authored 17:00
## sunlight and plausible local slope. All other cases retain full shadows.
const SOURCE=preload("tree_bank.gd")
const SHADER=preload("source_shadow.gdshader")
const NAMES=["poplar","willow","fruit","west_orchard"]
const MESHES=[preload("poplar_shadow_proxy.res"),preload("willow_shadow_proxy.res"),preload("fruit_shadow_proxy.res"),preload("west_orchard_shadow_proxy.res")]
const MASKS=["res://assets/yozgand_real/anatomical_trees/poplar_shadow_mask.res","res://assets/yozgand_real/anatomical_trees/willow_shadow_mask.res","res://assets/yozgand_real/anatomical_trees/fruit_shadow_mask.res","res://assets/yozgand_real/anatomical_trees/west_orchard_shadow_mask.res"]
const CENTERS=[Vector3(.128532,5.04383,.24642),Vector3(.30506,3.36832,.365991),Vector3(.238797,2.24593,.457346),Vector3(.239452,3.07051,.4586)]
const RADII=[5.20648,3.75037,3.06987,3.66002]
const CUTS=[.54,.48,.62,.55]
const SUN=Vector3(-.904655,.406737,.127142)
static var materials:Array[ShaderMaterial]=[]

static func proxy_for(high:Mesh,pose:Transform3D,sun:DirectionalLight3D)->Dictionary:
 if high==null or not is_instance_valid(sun) or not sun.is_visible_in_tree() or not sun.shadow_enabled:return {}
 var k:int=NAMES.find(high.resource_path.get_file().trim_suffix("_near.res"))
 if k<0 or not pose.basis.is_finite() or absf(pose.basis.determinant())<.0001:return {}
 # Native directional light travels along -Z. Toward-light vector is +Z.
 var d:=sun.global_basis.z.normalized()
 if d.dot(SUN.normalized())<.99996:return {}
 var elevation:=rad_to_deg(asin(clampf((pose.basis.inverse()*SUN).normalized().y,-1.,1.)))
 if elevation<12. or elevation>36.:return {}
 if materials.is_empty():
  materials.resize(4)
 if materials[k]==null:
  SOURCE.medium(0)
  var m:=ShaderMaterial.new()
  m.shader=SHADER
  m.set_shader_parameter("source_mask",load(MASKS[k]))
  m.set_shader_parameter("tree_center",CENTERS[k])
  m.set_shader_parameter("tree_radius",RADII[k])
  m.set_shader_parameter("sun_world",SUN)
  m.set_shader_parameter("coverage_cutoff",CUTS[k])
  MESHES[k].surface_set_material(0,SOURCE.material)
  MESHES[k].surface_set_material(1,m)
  materials[k]=m
 var r:float=RADII[k]*1.8
 return {"mesh":MESHES[k],"bounds":AABB(CENTERS[k]-Vector3.ONE*r,Vector3.ONE*(2.*r))}
