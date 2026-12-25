extends SceneTree
const ART=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const PATH="res://assets/corolla_cabin/charcoal_woven.png"
var failed:=0
var total:=0
func ck(b:bool,s:String):
 total+=1
 if not b:failed+=1;push_error(s)
func _initialize():run.call_deferred()
func run():
 var st:=ART.new()
 var raw:Node3D=st._source(st.COROLLA,"premium_near")
 var cooked:Node3D=st._premium(st.COROLLA,"premium_near")
 var neighbor:Node3D=st._premium(st.COROLLA,"premium_near")
 var far:Node3D=st._premium(st.COROLLA,"premium_far")
 var cloth:StandardMaterial3D
 var authored:StandardMaterial3D
 var share:StandardMaterial3D
 var before:=0;var after:=0;var near_uses:=0
 for obj:Node3D in [raw,cooked,neighbor,far]:
  var cabin:=obj.find_child("CorollaCabin",true,false) as MeshInstance3D
  if obj==far:ck(cabin==null,"distant shell has no drawn cabin");continue
  ck(cabin!=null,"complete close cabin exists")
  if cabin==null:continue
  for m:MeshInstance3D in obj.find_children("*","MeshInstance3D",true,false):
   for i in m.mesh.get_surface_count():
    var mat:=m.mesh.surface_get_material(i) as StandardMaterial3D
    if mat==null:continue
    if obj==cooked and mat.albedo_texture!=null and mat.albedo_texture.resource_path==PATH:near_uses+=1
    if m!=cabin or mat.resource_name!="Cabin · woven":continue
    if obj==raw:authored=mat;before=m.mesh.surface_get_array_index_len(i)
    elif obj==cooked:cloth=mat;after=m.mesh.surface_get_array_index_len(i)
    else:share=mat
 ck(near_uses==1,"exactly one authored surface uses artist texture")
 ck(authored!=null and cloth!=null and share!=null,"three matching textile surfaces")
 if authored!=null and cloth!=null and share!=null:
  ck(cloth.albedo_texture.resource_path==PATH and authored.albedo_texture.resource_path!=PATH,"only processed close model uses replacement")
  ck(cloth.albedo_texture==share.albedo_texture,"shared texture across nearby cars")
  ck(cloth.albedo_texture.get_size()==Vector2(256,256),"mobile-size swatch")
  ck(cloth.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,"mipmap based filtering")
  ck(cloth.roughness==authored.roughness and cloth.metallic==authored.metallic,"authored cloth roughness and non-metal preserved")
  ck(before>0 and before==after,"original insert geometry unchanged")
 print("COROLLA_SEAT ",total-failed,"/",total," indices ",before," -> ",after," near surfaces using replacement=",near_uses)
 for o:Node3D in [raw,cooked,neighbor,far]:o.free()
 quit(0 if failed==0 else 1)
