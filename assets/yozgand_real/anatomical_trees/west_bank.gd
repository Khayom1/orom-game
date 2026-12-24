extends RefCounted
## Same-source anatomy with the historical Western Orchard stem dimensions
## and narrower authored crown envelopes; both use the shared atlas.
const ART=preload("tree_bank.gd")
const MID=[preload("west_shelter_mid.res"),preload("west_orchard_mid.res")]
const HIGH=[preload("west_shelter_near.res"),preload("west_orchard_near.res")]
const FAR=[preload("west_shelter_far.res"),preload("west_orchard_far.res")]
const PORTRAITS=preload("west_far_atlas.res")
static var far_material:ShaderMaterial
static func setup()->void:
 if far_material!=null:return
 ART.medium(0) # initializes actual shared near material
 far_material=ShaderMaterial.new()
 far_material.shader=ART.SHADER;far_material.set_shader_parameter("tree_atlas",PORTRAITS)
 for k in 2:
  MID[k].surface_set_material(0,ART.material)
  HIGH[k].surface_set_material(0,ART.material)
  FAR[k].surface_set_material(0,far_material)
static func medium(k:int)->ArrayMesh:
 setup();return MID[k]
static func high(k:int)->ArrayMesh:
 setup();return HIGH[k]
static func distant(k:int)->ArrayMesh:
 setup();return FAR[k]
