extends SceneTree
## Exports allowlisted Yozgand scenery directly from Code33. Never start the district,
## its characters, cars, western expansion, or weather. Positive X east, positive Z south.
const T=preload("res://assets/panj_yozgand_real/terrain/terrain.tscn")
const S=preload("res://assets/yozgand_real/streets.gd")
const R=preload("res://game/yozgand/route_corridor.gd")
const MAP=preload("res://game/yozgand/yozgand.json")
const CIV=preload("res://game/yozgand/civic.json")
const HOMES=preload("res://world/yozgand/family_sites.json")
const ROUTE=preload("res://game/yozgand/route.json")
const DEM=preload("res://game/yozgand/corridor-dem.json")
var out:String
var rows:Array=[]
var failed:=false
func _initialize():call_deferred("run")
func arr(v:Vector3)->Array:return [v.x,v.y,v.z]
func run():
 var args:=OS.get_cmdline_user_args()
 if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
 out=args[0]
 var civic:Array=CIV.data
 var pads:Array=HOMES.data.pads.duplicate(true)
 for site in civic:pads.append(site.pad)
 var t=T.instantiate();t.make_collision=false;t.configure_pads(pads);root.add_child(t)
 var elevation=Callable(t,"height_local")
 var roads:Array=MAP.data.roads.duplicate(true)
 var route=R.new()
 if not route.setup(ROUTE.data,elevation,roads,DEM.data):quit(3);return
 var panj_origin:Vector3=route.point_at(route.length_m)
 route.free()
 for site in civic:roads.append({"id":"service:"+str(site.id),"kind":"footway","width_m":1.7,"points":[site.gate,site.join]})
 var streets=S.new();root.add_child(streets)
 var stat:Dictionary=streets.build(roads,MAP.data.fields,elevation,{"north_ditch":MAP.data.north_ditch})
 if stat.roads<15 or stat.fields!=3:quit(4);return
 var surface=streets.get_node("RoadFieldSurface")
 var road_mat=StandardMaterial3D.new();road_mat.vertex_color_use_as_albedo=true;road_mat.roughness=0.95
 # Shader wetness and bearing data are not transparency; export opaque RGB vertex colours.
 var sa=surface.mesh.surface_get_arrays(0)
 var colors:PackedColorArray=sa[Mesh.ARRAY_COLOR]
 for j in colors.size():
  var c:=colors[j];c.a=1.0;colors[j]=c
 sa[Mesh.ARRAY_COLOR]=colors
 var rmesh:=ArrayMesh.new();rmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,sa);rmesh.surface_set_material(0,road_mat)
 save_static("local_streets_fields",rmesh,Vector3.ZERO,0,"assets/yozgand_real/streets.gd",false)
 var earth=StandardMaterial3D.new();earth.roughness=.98;earth.albedo_texture=load("res://assets/panj_yozgand_real/terrain/fields.webp")
 var chunks:=0
 for terrain:MeshInstance3D in t.get_node("SurfaceTiles").get_children():
  # Include all and only cells touched by the settlement's mapped mask or local road bounding region.
  var box:=terrain.get_aabb()
  if box.end.x<=-337.1 or box.position.x>=530.25 or box.end.z<=-479.25 or box.position.z>=438.4:continue
  var m:Mesh=terrain.mesh.duplicate();m.surface_set_material(0,earth);chunks+=1
  save_static(str(terrain.name).to_lower(),m,Vector3.ZERO,0,"assets/panj_yozgand_real/terrain/terrain.gd",true)
 for site in civic:
  if not site.id in ["mosque","school","clinic","shop"]:continue
  var art=(load(site.scene) as PackedScene).instantiate()
  var flat:=ArrayMesh.new()
  flatten(art,Transform3D.IDENTITY,flat)
  art.free()
  var y:float=elevation.call(site.pad.center[0],site.pad.center[1])
  save_static(site.id,flat,Vector3(site.position[0],y,site.position[1]),rad_to_deg(site.yaw),site.scene.trim_prefix("res://"),false)
 if failed or chunks<4:quit(5);return
 var f=FileAccess.open(out.path_join("yozgand.json"),FileAccess.WRITE)
 if f==null:quit(6);return
 f.store_string(JSON.stringify({"schema":1,"rows":rows,"panj_origin_godot_m":arr(panj_origin),"terrain_chunks":chunks,"street_stats":stat,"mapped_road_ids":MAP.data.roads.map(func(x):return x.id),"civic_paths":civic.size()}, "  ")+"\n");f.close()
 print("YOZGAND_NATIVE_EXPORT ",rows.size()," meshes, ",chunks," terrain chunks; roads ",stat.roads," fields ",stat.fields," Panj ",panj_origin);quit()
func flatten(n:Node,base:Transform3D,target:ArrayMesh):
 if n is Node3D and not n.visible:return
 var xf=base*n.transform if n is Node3D else base
 if n is MeshInstance3D and n.mesh!=null:
  for i in n.mesh.get_surface_count():
   if n.mesh.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:continue
   var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.append_from(n.mesh,i,xf)
   var mat=n.get_active_material(i)
   if mat:st.set_material(mat)
   st.commit(target)
 for ch in n.get_children():flatten(ch,xf,target)
func save_static(id:String,m:Mesh,p:Vector3,yaw:float,source:String,ground:bool):
 if m.get_surface_count()==0:push_error(id+" empty");failed=true;return
 var mesh:=MeshInstance3D.new();mesh.mesh=m;mesh.name="YZ_"+id;var n=Node3D.new();n.add_child(mesh);mesh.owner=n
 var doc:=GLTFDocument.new();var state:=GLTFState.new()
 var err=doc.append_from_scene(n,state);var file="yz_"+id+".glb"
 if err==OK:err=doc.write_to_filesystem(state,out.path_join(file))
 n.free()
 if err!=OK:push_error(file+" export failed");failed=true;return
 rows.append({"id":id,"file":file,"source":source,"position_godot_m":arr(p),"yaw_godot_deg":yaw,"ground":ground,"triangle_count":m.get_faces().size()/3})
