extends SceneTree
## Independent vertex-skinned contact witness, not a second variant of pivot-only tests.
const Rig:=preload("res://companion.gd")
var errors:Array[String]=[]
func ck(truth:bool,code:String)->void:
 if not truth and not errors.has(code):
  errors.append(code)

func _initialize()->void:
 call_deferred("run")

func patched(p:Vector3,joints:PackedInt32Array,weights:PackedFloat32Array,index:int,
  skin:Skin,rig:Skeleton3D)->Vector3:
 var v:=Vector3.ZERO
 for k in 4:
  var w:=weights[index*4+k]
  if w==0:
   continue
  var bind:=joints[index*4+k]
  var number:=skin.get_bind_bone(bind)
  if number<0:
   number=rig.find_bone(skin.get_bind_name(bind))
  v+=w*(rig.get_bone_global_pose(number)*(skin.get_bind_pose(bind)*p))
 return v

func run()->void:
 var results:={}
 for species in ["dog","cat"]:
  var actor:=Rig.new()
  actor.species=species
  actor.fixture_id="fixture:independent-"+species
  actor.position=Vector3(.37,.21,-.16)
  actor.rotation.y=.34
  root.add_child(actor)
  var meta:Dictionary=actor.inventory()
  ck(meta.get("ready",false) and meta["visual_only"] and not meta["terrain_contact_authority"],
     "unexpected fixture authority")
  var rig:Skeleton3D=actor.get_node("Anatomy")
  var view:MeshInstance3D=actor.get_node("OneSurface")
  var point_checks:=0
  var support_checks:=0
  var gait_mix_samples:=0
  var min_sole:=1.0
  var planted_max:=0.0
  var reconstruction_error:=0.0
  var raw:Array=[]
  for tier in 2:
   actor.set_visual_lod(tier)
   var mesh: ArrayMesh=view.mesh
   var surfaces:=mesh.get_surface_count()
   var mat:StandardMaterial3D=mesh.surface_get_material(0)
   var arrays := mesh.surface_get_arrays(0)
   var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
   var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
   var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
   var joints:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
   var box:=mesh.get_aabb()
   var tri:= int(ix.size()/3.0)
   ck(surfaces==1 and mat.vertex_color_use_as_albedo and
      mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture==null,
      "untextured one-surface material")
   ck(tri<=(1500 if tier==0 else 750) and box.end.y>(.70 if species=="dog" else .40) and
      box.end.y<(.88 if species=="dog" else .52),"metric shape or triangle budget")
   raw.append({"height_m":snappedf(box.end.y,.00001),"triangles":tri,"surfaces":surfaces})
   for sample in 79:
    var projected_time:float=meta.period_s*(float(sample)/38.0+.0031)
    var gait:=0.0 if sample%5==0 else (.43 if sample%7==0 else 1.0)
    if gait==.43:
     gait_mix_samples+=1
    ck(actor.set_visual_sample(projected_time,gait),"valid sample refused")
    var actual:Dictionary=actor.export_skinned_preview()
    var contacts:Array=actor.contacts()
    var all_paws:Dictionary={}
    var points:Array=actual.verts
    ck(points.size()==vertices.size() and actual.units=="metres" and actual.lod==tier,
      "visual mesh export does not match native arrays")
    for entry in contacts:
     all_paws[entry.paw]=INF
    for i in vertices.size():
     var tag:=joints[4*i]
     var bone:=view.skin.get_bind_bone(tag)
     if bone<0:
      bone=rig.find_bone(view.skin.get_bind_name(tag))
     var w:=patched(vertices[i],joints,weights,i,view.skin,rig)
     if all_paws.has(bone):
      all_paws[bone]=minf(all_paws[bone],actor.to_local(actor.to_global(w)).y)
     var res:Vector3=Vector3(points[i][0],points[i][1],points[i][2])
     reconstruction_error=maxf(reconstruction_error,(w-res).length())
     point_checks+=1
    for entry in contacts:
     var m:float=all_paws[entry.paw]
     min_sole=minf(min_sole,m)
     ck(is_finite(m) and m>=-.00002,"actual skinned paw penetrates floor")
     ck(absf(m-float(entry.sole_clearance_m))<.00002,"skinned paw differs from its contact tag")
     if entry.stance:
      planted_max=maxf(planted_max,absf(m))
      ck(absf(m)<.00002,"planted skinned paw is not on flat plane")
      support_checks+=1
   var before:=actor.export_skinned_preview()
   var old:=actor.contacts()
   ck(not actor.set_visual_lod(-1) and not actor.set_visual_lod(7) and
      not actor.set_visual_sample(NAN,.5) and not actor.set_visual_sample(-.01,.5) and
      not actor.set_visual_sample(43200.01,.5) and not actor.set_visual_sample(.45,INF)
      and actor.export_skinned_preview()==before and actor.contacts()==old,
      "invalid API inputs altered skinned frame")
  ck(reconstruction_error<.00002,"disagreed with weighted native joint transforms")
  results[species]={"source_geometry":raw,"skinned_points_verified":point_checks,
    "planted_paws_verified":support_checks,"blend_samples":gait_mix_samples,
    "floor_min_m":snappedf(min_sole,.00000001),"floor_error_m":snappedf(planted_max,.00000001),
    "mesh_reconstruction_error_m":snappedf(reconstruction_error,.00000001)}
  actor.free()
 print("PEER_PAW "+JSON.stringify({"species":results,"failures":errors}))
 quit(0 if errors.is_empty() else 2)
