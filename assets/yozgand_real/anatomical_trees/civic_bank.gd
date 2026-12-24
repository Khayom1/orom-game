extends RefCounted
const ART=preload("tree_bank.gd")
const MID=preload("civic_mid.res")
const HIGH=preload("civic_near.res")
const FAR=preload("civic_far.res")
const PORTRAIT=preload("civic_far_atlas.res")
const SHADER=preload("civic_tree.gdshader")
static var material:ShaderMaterial
static var far_material:ShaderMaterial
static func resources()->Dictionary:
 if material==null:
  material=ShaderMaterial.new();material.shader=SHADER;material.set_shader_parameter("tree_atlas",ART.PHOTO)
  far_material=ShaderMaterial.new();far_material.shader=SHADER;far_material.set_shader_parameter("tree_atlas",PORTRAIT)
  MID.surface_set_material(0,material);HIGH.surface_set_material(0,material);FAR.surface_set_material(0,far_material)
 return {"meshes":[MID,MID,FAR],"high":HIGH,"shade":MID,"material":material,"far_material":far_material}
