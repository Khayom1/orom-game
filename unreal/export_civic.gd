extends SceneTree
## Godot-side, offline bridge. Flattens only static source meshes, without scripts or gameplay.
## Paths/placement use Code33's original civic art and signed yaw, not geographical guesses.
const RURAL=preload("res://game/rural_layout.gd")
const SOURCES={
 "surface":["procedural:Code33 civic streets",RURAL.CHASHMASOR_BAZAAR],
 "school":["res://assets/school/orom_school_far.scn",RURAL.CHASHMASOR_SCHOOL],
 "reception":["res://assets/reception/reception_far.scn",RURAL.CHASHMASOR_PUBLIC_RECEPTION],
 "hospital":["res://assets/hospital/hospital_far.scn",RURAL.CHASHMASOR_HOSPITAL],
 "pharmacy":["res://assets/storefronts/pharmacy_far.scn",RURAL.CHASHMASOR_PHARMACY],
 "grocery":["res://assets/storefronts/grocery_far.scn",RURAL.CHASHMASOR_SHOP],
 "enamel":["res://game/yozgand/panj_market_fascias.res",RURAL.CHASHMASOR_BAZAAR]
}
func _initialize():
 call_deferred("_export_all")
func _export_all():
 var args:=OS.get_cmdline_user_args()
 if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):
  push_error("Expected an existing staging directory after --");quit(2);return
 var out:=args[0]
 var placements:Array=[]
 for key in SOURCES:
  var src:String=SOURCES[key][0]
  var layout:Dictionary=SOURCES[key][1]
  var source=_civic_surface() if key=="surface" else load(src)
  if source==null:
   push_error(src);quit(3);return
  var scene:Node3D
  if source is Mesh:
   scene=MeshInstance3D.new();scene.mesh=source
  else:scene=source.instantiate()
  var flat:=ArrayMesh.new()
  _append(scene,Transform3D.IDENTITY,flat)
  scene.free()
  if flat.get_surface_count()==0:push_error(src);quit(4);return
  var node:=MeshInstance3D.new();node.name="Panj_"+str(key);node.mesh=flat
  # Use a container to avoid losing mesh-root geometry in legacy GLTF exporters.
  var top:=Node3D.new();top.name="PanjContext";top.add_child(node);node.owner=top
  var doc:=GLTFDocument.new();var state:=GLTFState.new()
  var err:=doc.append_from_scene(top,state);var file_name:="panj_"+str(key)+".glb"
  if err==OK:err=doc.write_to_filesystem(state,out.path_join(file_name))
  top.free()
  if err!=OK:push_error(file_name+" export failed");quit(5);return
  var offset:Vector3=layout.position-RURAL.CHASHMASOR_BAZAAR.position
  placements.append({"id":key,"file":file_name,"source":src,"offset_east_up_south_m":[offset.x,offset.y,offset.z],"yaw_godot_deg":rad_to_deg(layout.yaw),"surfaces":flat.get_surface_count()})
 var f:=FileAccess.open(out.path_join("panj_civic_art.json"),FileAccess.WRITE)
 if f==null:quit(6);return
 f.store_string(JSON.stringify(placements,"  ")+"\n");f.close();print("OROM_CIVIC_EXPORTED ",placements.size());quit()
func _append(n:Node,parent_x:Transform3D,mesh:ArrayMesh):
 var xf=parent_x*n.transform if n is Node3D else parent_x
 if n is MeshInstance3D and n.mesh!=null:
  for i in n.mesh.get_surface_count():
   if n.mesh.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:continue
   var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
   st.append_from(n.mesh,i,xf)
   var mat=n.get_active_material(i)
   if mat!=null:st.set_material(mat)
   st.commit(mesh)
 for child in n.get_children():_append(child,xf,mesh)

func _civic_surface()->ArrayMesh:
 # Actual Code33 plane and bypass centerlines. Preview ground surround is a flat apron,
 # not a copy of the district DEM or the shader-based Godot ground shading.
 var mesh:=ArrayMesh.new()
 var depot:Vector3=RURAL.CHASHMASOR_BAZAAR.position
 var ground:=StandardMaterial3D.new()
 ground.albedo_texture=_baked_civic_earth()
 ground.albedo_color=Color.WHITE;ground.roughness=.94
 var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(ground)
 var corners=[Vector3(-140,-.22,-130),Vector3(140,-.22,-130),Vector3(-140,-.22,145),Vector3(140,-.22,145)]
 for i in [0,1,2,1,3,2]:_vert(st,corners[i],4.0)
 st.commit(mesh)
 var road:=StandardMaterial3D.new();road.albedo_color=Color.WHITE;road.roughness=.86
 road.albedo_texture=_baked_asphalt()
 var lane:=SurfaceTool.new();lane.begin(Mesh.PRIMITIVE_TRIANGLES);lane.set_material(road)
 for street:Dictionary in RURAL.CHASHMASOR_STREETS:
  var pts:Array=street.points;var left:Array=[];var right:Array=[]
  for i in pts.size():
   var a:Vector3=pts[i]-pts[maxi(0,i-1)];var b:Vector3=pts[mini(pts.size()-1,i+1)]-pts[i]
   a.y=0;b.y=0
   if i==0:a=b
   if i==pts.size()-1:b=a
   a=a.normalized();b=b.normalized()
   var n0:=Vector3(a.z,0,-a.x);var n1:=Vector3(b.z,0,-b.x);var n:Vector3=(n0+n1).normalized()
   var spread:=float(street.width)/maxf(.65,n.dot(n1))
   var p:Vector3=pts[i]-depot+Vector3.UP*.015
   left.append(p-n*spread);right.append(p+n*spread)
  for j in range(pts.size()-1):
   for v in [left[j],right[j],left[j+1],right[j],right[j+1],left[j+1]]:_vert(lane,v,4.)
 lane.commit(mesh)
 return mesh

func _vert(st:SurfaceTool, p:Vector3, period:float):
 st.set_normal(Vector3.UP);st.set_uv(Vector2(p.x,p.z)/period);st.add_vertex(p)


func _baked_asphalt()->ImageTexture:
 # This file is source shader data (R chips, G grit, B seams), never RGB paint.
 var packed:Texture2D=load("res://assets/yozgand_real/road_aggregate.webp")
 var src:=packed.get_image()
 if src.is_compressed():src.decompress()
 var dst:=Image.create_empty(src.get_width(),src.get_height(),false,Image.FORMAT_RGB8)
 for y in src.get_height():
  for x in src.get_width():
   var c:=src.get_pixel(x,y)
   var v:=.30+.30*(c.r-.5)+.08*(c.g-.5)-.04*c.b
   dst.set_pixel(x,y,Color(v,v+.004,v-.006).linear_to_srgb())
 return ImageTexture.create_from_image(dst)

func _baked_civic_earth()->ImageTexture:
 # Code33 uses this as packed scalar data, not painted RGB. Keep its fine
 # grain while avoiding saturated cyan/red earth when exported to Unreal.
 var packed:Texture2D=load("res://assets/yozgand_real/materials/packed_ground.webp")
 var src:=packed.get_image()
 if src.is_compressed():src.decompress()
 var dst:=Image.create_empty(src.get_width(),src.get_height(),false,Image.FORMAT_RGB8)
 for y in src.get_height():
  for x in src.get_width():
   var grain:=src.get_pixel(x,y).r
   var earth:=Color(.33,.277,.209).lerp(Color(.475,.414,.327),grain)
   dst.set_pixel(x,y,earth.linear_to_srgb())
 return ImageTexture.create_from_image(dst)
