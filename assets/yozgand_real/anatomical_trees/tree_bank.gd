extends RefCounted
## Immutable imported, shared source-model anatomy. Both render tiers use one
## atlas and surface; this bank never changes collision or placement.
const MID=[preload("poplar_mid.res"),preload("willow_mid.res"),preload("fruit_mid.res")]
const HIGH=[preload("poplar_near.res"),preload("willow_near.res"),preload("fruit_near.res")]
const FAR=[preload("poplar_far.res"),preload("willow_far.res"),preload("fruit_far.res")]
const PHOTO=preload("tree_texture.res")
const PORTRAITS=preload("far_atlas.res")
const SHADER=preload("anatomical_tree.gdshader")
static var material:ShaderMaterial
static var distant_material:ShaderMaterial

static func _ensure()->void:
 if material!=null:return
 material=ShaderMaterial.new()
 material.shader=SHADER;material.set_shader_parameter("tree_atlas",PHOTO)
 distant_material=ShaderMaterial.new()
 distant_material.shader=SHADER;distant_material.set_shader_parameter("tree_atlas",PORTRAITS)
 for i:int in 3:
  MID[i].surface_set_material(0,material)
  HIGH[i].surface_set_material(0,material)
  FAR[i].surface_set_material(0,distant_material)

static func medium(k:int)->ArrayMesh:
 _ensure();return MID[k]

static func high(k:int)->ArrayMesh:
 _ensure();return HIGH[k]

static func distant(k:int)->ArrayMesh:
 _ensure();return FAR[k]

static func register_close(batch:MultiMeshInstance3D,k:int,poses:Array[Transform3D],colors:PackedColorArray,detail_override:ArrayMesh=null)->void:
 if k<0 or k>=3 or batch==null or not batch.is_inside_tree() or batch.multimesh==null or not batch.multimesh.use_colors:return
 if poses.size()>batch.multimesh.instance_count or colors.size()!=poses.size():return
 var viewport:=batch.get_viewport()
 if viewport==null:return
 var controller:Node3D=viewport.get_meta(&"orom_tree_close_detail") if viewport.has_meta(&"orom_tree_close_detail") else null
 if not is_instance_valid(controller):
  controller=load("res://assets/yozgand_real/anatomical_trees/close_detail.gd").new()
  controller.name="AnatomicalTreeDetail"
  viewport.set_meta(&"orom_tree_close_detail",controller)
  viewport.call_deferred("add_child",controller)
 controller.call("register",batch,k,poses,colors,detail_override)

# Civic grove owns an existing dynamic visible prefix, unlike the immutable
# stock cells. Rebind only when that prefix changes, reconciling close slots
# atomically to the same authored stem (not the transient MultiMesh slot).
static func refresh_close(batch:MultiMeshInstance3D,k:int,poses:Array[Transform3D],colors:PackedColorArray,detail_override:ArrayMesh=null)->void:
 if batch==null or not batch.is_inside_tree():return
 var viewport:=batch.get_viewport()
 if viewport==null:return
 if not viewport.has_meta(&"orom_tree_close_detail"):
  if not poses.is_empty():register_close(batch,k,poses,colors,detail_override)
  return
 var controller:Node3D=viewport.get_meta(&"orom_tree_close_detail")
 if is_instance_valid(controller):controller.call("rebind",batch,k,poses,colors,detail_override)
