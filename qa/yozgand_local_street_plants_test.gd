extends SceneTree
## Exact authored-and-submitted native positions from the actual world.
## It verifies independent original inventory and new physical tree cores,
## native meshes reused, and all three region-local streams.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const DATA=preload("res://game/yozgand/local-street-verges.json")
var yes:=0
var no:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,what:String)->void:
 if ok:yes+=1
 else:
  no+=1
  if no<10:printerr("LOCAL_STREET_FAIL ",what)
func run()->void:
 var w:=AREA.instantiate() as Node3D;root.add_child(w)
 for i in 10:await process_frame
 if not w.build_ok:ck(false,"actual world build");quit(1);return
 var old:Node3D=w.settlement_plants;var add:Node3D=old.additional_streets
 var bank:Node3D=w.get_node("OrchardsCourtyardsAndTreeLines")
 ck(old.count==667 and is_instance_valid(add),"original historical greenery preserved")
 var tree_count:=0;var grass_count:=0;var shrub_count:=0
 var by_region:Dictionary={};var samples:Dictionary={}
 for row:Array in add.admitted:
  var region:String=row[0];var k:int=row[1];var tf:Transform3D=row[2]
  by_region[region]=int(by_region.get(region,0))+1
  tree_count+=int(k<3);grass_count+=int(k==3);shrub_count+=int(k==4)
  var p:=Vector2(tf.origin.x,tf.origin.z)
  ck(tf.is_finite() and w.corridor.nearest(p).z>22.,"new local art avoids trunk-road meadow and road core")
  if k<3 and (not samples.has(region) or samples[region].size()<10):
   if not samples.has(region):samples[region]=[]
   samples[region].append(tf)
 ck(tree_count>80 and grass_count>1800 and shrub_count>300 and by_region.size()==3,"substantial admitted native plants in all requested regions")
 w.install_solo_landscape()
 var peak_trees:=0;var peak_herbs:=0;var rays:=0;var hits:=0;var mesh_count:=0
 for region:String in samples:
  for tf:Transform3D in samples[region]:
   var p:=tf.origin
   w.set_visit_focus(p)
   for i in 200:
    if add.queue.is_empty():break
    await process_frame
   await physics_frame;await physics_frame
   var k:Vector2i=add._cell(Vector2(p.x,p.z))
   ck(add.trees.has(k),"actual new tree group loaded "+region)
   var direct:=root.get_world_3d().direct_space_state
   var mid:=p+Vector3.UP*.94
   var hit:=direct.intersect_ray(PhysicsRayQueryParameters3D.create(mid+Vector3.RIGHT*.68,mid-Vector3.RIGHT*.68,1))
   rays+=1
   if hit and hit.collider.get_meta("impact_material",&"")==&"wood":hits+=1
   for cell:Node3D in add.herbs.values():
    for mesh:MultiMeshInstance3D in cell.get_children():
     ck(mesh.multimesh.mesh==bank._near[3] or mesh.multimesh.mesh==bank._near[4],"shared detailed native shrubs and grass, no new GPU mesh duplicated")
     mesh_count+=1
   peak_trees=maxi(peak_trees,add.trees.size());peak_herbs=maxi(peak_herbs,add.herbs.size())
 ck(hits==rays,"all sampled new tree stems physically tangible")
 var open:Vector3=w.corridor.point_at(3500.)
 w.set_visit_focus(open)
 for i in 200:
  if add.queue.is_empty():break
  await process_frame
 ck(add.trees.is_empty() and add.herbs.is_empty(),"remote settlement batches retired on country trunk")
 print("LOCAL_STREET_PLANTS ",JSON.stringify({"pass":yes,"fail":no,"regions":by_region,"new_trees":tree_count,"new_grass":grass_count,"new_shrubs":shrub_count,"rejected":add.rejected,"stem_rays":rays,"stem_hits":hits,"peak_tree_cells":peak_trees,"peak_herb_cells":peak_herbs,"native_mesh_checks":mesh_count}))
 quit(1 if no else 0)
