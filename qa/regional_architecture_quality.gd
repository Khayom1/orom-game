extends SceneTree
const KIT=preload("res://assets/yozgand_real/exterior_kit.gd")
const FINISH=preload("res://assets/yozgand_real/materials/regional_exterior_finish.gd")
var checks:=0
var passed:=0
func _initialize()->void:run.call_deferred()
func ok(value:bool,where:String)->void:
 checks+=1
 if value:passed+=1
 else:printerr("REGIONAL_ARCH_FAIL ",where)
func datum(_x:float,_z:float)->float:return 0.
func snapshot(kit:Node3D)->Dictionary:
 var out:={}
 for cell in kit.get_children():
  var base:=cell.get_node_or_null("Envelopes") as MeshInstance3D
  var body:=cell.get_node_or_null("ClosedShell") as StaticBody3D
  if base==null:continue
  var a:=base.mesh.surface_get_arrays(0)
  var faces:=PackedVector3Array()
  if body!=null:faces=(body.get_child(0) as CollisionShape3D).shape.get_faces()
  var near:=cell.get_node_or_null("FacadeNear") as MeshInstance3D
  out[String(cell.name)]={"position":cell.position,"vertices":a[Mesh.ARRAY_VERTEX],"normals":a[Mesh.ARRAY_NORMAL],"indices":a[Mesh.ARRAY_INDEX],"collision":faces,"near":near!=null,"range":near.visibility_range_end if near!=null else 0.,"shadow":near.cast_shadow if near!=null else 0}
 return out
func region(label:String,records:Array,excluded:Array=[],yards:Dictionary={})->void:
 var total:=0;var windows:=0;var doors:=0;var old_tri:=0;var new_tri:=0
 for start in range(0,maxi(1,records.size()),40):
  var subset:=records.slice(start,mini(start+40,records.size()))
  var old:Node3D=KIT.new();root.add_child(old)
  var baseline:Dictionary=await old.build(subset,datum,excluded,yards)
  var snap:=snapshot(old);old.free()
  var revised:Node3D=KIT.new();revised.regional_architecture=true;root.add_child(revised)
  var report:Dictionary=await revised.build(subset,datum,excluded,yards)
  var now:=snapshot(revised)
  ok(snap==now,label+" same envelope vertices/indices/normals, collision faces, positions, near batches/visibility")
  ok(report.buildings==baseline.buildings and report.base_triangles==baseline.base_triangles and report.collision_triangles==baseline.collision_triangles,label+" same footprint / collider counts")
  ok(revised._mat.get_shader_parameter("panj_architecture_pbr")==true,label+" live opt-in shader")
  total+=int(report.buildings);windows+=int(report.fitted_windows);doors+=int(report.fitted_doors);old_tri+=int(baseline.detail_triangles);new_tri+=int(report.detail_triangles)
  revised.free()
 if not records.is_empty():ok(total>0 and windows>0 and doors>0 and new_tri>old_tri,label+" actual fitted geometric detail")
 print("REGIONAL_SHELLS ",label," buildings=",total," windows=",windows," doors=",doors," near_triangles ",old_tri," → ",new_tri)
func native_scene(path:String)->Dictionary:
 var pack:=load(path) as PackedScene
 ok(pack!=null,"authored scene "+path)
 if pack==null:return {}
 var site:=pack.instantiate() as Node3D
 var original:Array=[]
 for node in site.find_children("*","MeshInstance3D",true,false):
  var mi:=node as MeshInstance3D
  if mi.mesh==null:continue
  for i in mi.mesh.get_surface_count():
   var mat:=mi.get_active_material(i) as StandardMaterial3D
   if mat!=null:original.append([mi,i,mat,mi.mesh,mi.transform,mi.visible,mi.visibility_range_end])
 ok(original.size()>0,"nonempty original authored geometry "+path)
 var counts:Dictionary=FINISH.apply(site)
 ok(int(counts.get("surfaces",0))>0,"native material enhancement "+path)
 for data in original:
  var mi:MeshInstance3D=data[0];var prev:StandardMaterial3D=data[2]
  var now:=mi.get_active_material(data[1]) as StandardMaterial3D
  ok(mi.mesh==data[3] and mi.transform==data[4] and mi.visible==data[5] and mi.visibility_range_end==data[6],path+" preserved mesh/transforms/visibility")
  ok(now!=null and now.albedo_texture==prev.albedo_texture and now.albedo_color==prev.albedo_color and now.normal_texture==prev.normal_texture and now.roughness_texture==prev.roughness_texture and now.metallic_texture==prev.metallic_texture and now.transparency==prev.transparency and now.emission_enabled==prev.emission_enabled and now.emission_texture==prev.emission_texture,path+" preserved authored maps, opacity and emission")
 site.free()
 return counts
func run()->void:
 var data:Dictionary=(load("res://game/yozgand/yozgand.json") as JSON).data
 var homes:Dictionary=(load("res://world/yozgand/family_sites.json") as JSON).data
 var civic:Array=(load("res://game/yozgand/civic.json") as JSON).data
 var excluded:Array=[]
 for row in homes.placements:excluded.append(row.source_id)
 for row in civic:excluded.append_array(row.removed_ids)
 var fits:={}
 for r in (load("res://game/yozgand/route_play_clearance.json") as JSON).data.shells:fits[r.id]=r
 var records:Array=data.buildings.duplicate(true)
 for r in records:
  if r.id in excluded or not fits.has(r.id):continue
  r.footprint=fits[r.id].outline;r.center=fits[r.id].center;r.area_m2=fits[r.id].area_after_m2
 await region("Yozgand main",records,excluded)
 await region("Yozgand courtyard boundaries",[],[],(load("res://game/yozgand/frontages.json") as JSON).data)
 await region("Western Dehbaland",(load("res://game/yozgand/west-neighborhood.json") as JSON).data.buildings)
 var road_records:Array=[]
 for r in (load("res://game/yozgand/corridor-context.json") as JSON).data.building_candidates:
  if float(r.distance_to_route_m)>85.3:continue
  var id:=str(r.id)
  road_records.append({"id":id,"footprint":r.footprint,"kind":"outbuilding" if float(r.area_m2)<50. else "dwelling","floors":2 if float(r.area_m2)>110. and posmod(id.hash(),13)==0 else 1,"seed":id.hash()})
 await region("Route exterior candidates",road_records)
 var sites:Array=[]
 for r in (load("res://world/yozgand/family_catalog.json") as JSON).data.households:sites.append(r.scene)
 for r in (load("res://world/dehbaland/house_sites.json") as JSON).data.sites:sites.append(r.scene)
 for r in civic:sites.append(r.scene)
 var native_counts:={"surfaces":0,"filtered":0,"glazing":0,"mineral":0,"timber":0,"metal":0};var changed_sites:=0
 for p in sites:
  var n:=native_scene(str(p));changed_sites+=int(int(n.get("surfaces",0))>0)
  for key in native_counts:native_counts[key]+=int(n.get(key,0))
 ok(sites.size()==34 and changed_sites==sites.size() and native_counts.surfaces>0 and native_counts.glazing>0,"20+6 authored homes and 8 civic resources audited")
 print("REGIONAL_NATIVE scenes=",sites.size()," changed=",changed_sites," ",native_counts)
 var western:=(load("res://assets/yozgand_west/cells.json") as JSON).data.cells as Array
 var groups:=0;var fitted:=0
 for page in western:
  var packed:=load("res://assets/yozgand_west/"+str(page.file)) as PackedScene
  ok(packed!=null,"baked western near page "+str(page.file))
  if packed==null:continue
  var node:=packed.instantiate()
  for m in node.get_children():
   if not m is MeshInstance3D:continue
   groups+=1
   ok(m.mesh.get_surface_count()==1 and m.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and m.visibility_range_end>0.,"western same near draw/shadow policy")
   for uv in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
    if uv.x>=16. and uv.x<19.:fitted+=1
  node.free()
 ok(groups>0 and fitted>0,"baked western native fitted glazing exists")
 print("REGIONAL_WEST near_pages=",western.size()," groups=",groups," fitted_glazing_vertices=",fitted)
 print("REGIONAL_ARCHITECTURE ",passed,"/",checks)
 quit(0 if passed==checks else 1)
