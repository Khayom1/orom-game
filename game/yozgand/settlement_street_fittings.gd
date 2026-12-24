extends Node3D
## Authored daytime street hardware. Actual mapped street names, illustrative
## locations. No per-frame process, dynamic lights, glow or changes to roads.
const MESH:Mesh=preload("res://game/yozgand/street_lantern.res")
const SITES:JSON=preload("res://game/yozgand/street_fitting_sites.json")
const ENAMEL:Texture2D=preload("res://game/yozgand/street_enamel.webp")
const CELL:=224.
var admitted:Array[Dictionary]=[]
var rejected:=0
var batches:=0
var signs:=0
func _key(x:float,z:float,step:float)->Vector2i:
 return Vector2i(floori(x/step),floori(z/step))
func _remember(b:Dictionary,p:Vector2)->void:
 var k:=_key(p.x,p.y,6.)
 if not b.has(k):b[k]=[]
 b[k].append(p)
func _blocked(b:Dictionary,p:Vector2)->bool:
 var k:=_key(p.x,p.y,6.)
 for x in range(k.x-1,k.x+2):
  for z in range(k.y-1,k.y+2):
   for tree:Vector2 in b.get(Vector2i(x,z),[]):
    if p.distance_squared_to(tree)<12.25:return true
 return false
func setup(land:Node3D,native_plants:Array,rural_poles:Array)->void:
 if not admitted.is_empty() or not is_instance_valid(land.corridor):return
 var blocked:Dictionary={}
 for row:Array in native_plants:
  if int(row[2])<3:_remember(blocked,Vector2(row[0],row[1]))
 for r in rural_poles:
  if r is Vector2:_remember(blocked,r)
  elif r is Vector3:_remember(blocked,Vector2(r.x,r.z))
  elif r is Array and r.size()>=2:_remember(blocked,Vector2(r[0],r[1]))
 var utility:Node=land.corridor.get_node_or_null("RouteDistributionLine")
 if is_instance_valid(utility):
  for post:Dictionary in utility.placements:_remember(blocked,Vector2(post.p.x,post.p.z))
 var cells:Dictionary={}
 for s:Dictionary in SITES.data.sites:
  var p:=Vector2(s.x,s.z)
  if _blocked(blocked,p):rejected+=1;continue
  var y:float=land.corridor.base_height(p) if s.zone=="panj" else land.height_local(p.x,p.y)
  if not is_finite(y):continue
  var key:=_key(p.x,p.y,CELL)
  if not cells.has(key):cells[key]=[]
  var pose:=Transform3D(Basis(Vector3.UP,deg_to_rad(s.yaw)),Vector3(p.x,y,p.y))
  var it:={"world":pose,"label":int(s.label),"record":s}
  cells[key].append(it);admitted.append(it)
 var shape:=CylinderShape3D.new();shape.radius=.102;shape.height=5.93
 var label_mat:=StandardMaterial3D.new();label_mat.albedo_texture=ENAMEL
 label_mat.roughness=.45;label_mat.metallic=.14;label_mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 # All twelve tiny static enamel plates occupy only Panj. A single small
 # batch weighs less than dispatching often singly in each lamp cell.
 var label_origin:=Vector3(2840.,0.,5533.)
 var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES);surface.set_material(label_mat)
 for key:Vector2i in cells:
  var origin:=Vector3((key.x+.5)*CELL,0.,(key.y+.5)*CELL)
  var part:=Node3D.new();part.position=origin;part.name="Verge_%d_%d"%[key.x,key.y];add_child(part)
  var group:Array=cells[key]
  var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=MESH;mm.instance_count=group.size()
  var body:=StaticBody3D.new();body.name="VisibleGalvanisedShafts";body.collision_layer=1;body.collision_mask=0
  body.set_meta("impact_material",&"metal");part.add_child(body)
  for i in group.size():
   var it:Dictionary=group[i];var tf:Transform3D=it.world;tf.origin-=origin
   mm.set_instance_transform(i,tf)
   var owner:=body.create_shape_owner(body)
   body.shape_owner_set_transform(owner,tf.translated_local(Vector3.UP*2.965));body.shape_owner_add_shape(owner,shape)
   if it.label>=0:
    _plate(surface,Transform3D(tf.basis,tf.origin+origin-label_origin),int(it.label));signs+=1
  var view:=MultiMeshInstance3D.new();view.name="ShadedLanterns";view.multimesh=mm;part.add_child(view)
  view.visibility_range_end=665.;view.visibility_range_end_margin=45.;batches+=1
 if signs:
  var plaques:=MeshInstance3D.new();plaques.name="MappedStreetNames";plaques.mesh=surface.commit();plaques.position=label_origin
  plaques.visibility_range_end=850.;plaques.visibility_range_end_margin=45.;add_child(plaques);batches+=1
func _plate(st:SurfaceTool,pose:Transform3D,label:int)->void:
 # Standoff on the same standard; two opposite readable faces, no UI labels.
 var panel:=pose*Transform3D(Basis(Vector3.UP,.17),Vector3(.109,2.67,0))
 var top:=float(label)/4.+.0018;var bottom:=float(label+1)/4.-.0018
 for sign_side:float in [1.,-1.]:
  var n:=panel.basis*Vector3.RIGHT*sign_side
  var corners:=[Vector3(.025*sign_side,.177,.695*sign_side),Vector3(.025*sign_side,.177,-.695*sign_side),Vector3(.025*sign_side,-.177,-.695*sign_side),Vector3(.025*sign_side,-.177,.695*sign_side)]
  var tex:=[Vector2(.002,top),Vector2(.998,top),Vector2(.998,bottom),Vector2(.002,bottom)]
  for idx:int in [0,1,2,0,2,3]:
   st.set_normal(n);st.set_uv(tex[idx]);st.add_vertex(panel*corners[idx])
