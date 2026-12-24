extends SceneTree
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const STOCK=preload("res://assets/yozgand_real/foliage.gd")
var checks:=0
var errors:=0
func check(ok:bool,msg:String)->void:
 checks+=1
 if not ok:errors+=1;push_error(msg)
func _initialize()->void:run.call_deferred()
func run()->void:
 var bank:=STOCK.new();bank._make_meshes()
 var photos:Texture2D=ART.PHOTO
 check(photos.get_width()==2048 and photos.get_height()==2048,"genuine shared 2K leaf/bark atlas retained")
 check(photos.get_image().has_mipmaps(),"photographs retain full mipmap chain")
 var counts:Array=[]
 for k in 3:
  var mid:=ART.medium(k);var hi:=ART.high(k);var far:=ART.distant(k)
  check(bank._near[k]==mid and bank._far[k]==far,"actual native shared bank uses replacement resources")
  check(mid.get_surface_count()==1 and hi.get_surface_count()==1 and far.get_surface_count()==1,"one geometry surface per tier")
  var h:=hi.surface_get_array_index_len(0)/3
  var m:=mid.surface_get_array_index_len(0)/3
  check(h>35000 and m<=[264,352,592][k],"native detailed geometry, bounded medium geometry")
  check(far.surface_get_array_len(0)==12,"four same-source distant portrait triangles")
  var a:=hi.surface_get_arrays(0)
  var tag:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
  var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
  var leaf:=0
  for i in tag.size()/3:
   var j:=i*3
   if tag[j].x>=.75:
    leaf+=1
    # Every high leaf triangle uses actual original leaf photograph quadrant,
    # never a full-crown/cluster photographic plane.
    check(uv[j].x>=.5 and uv[j].y<.5 and uv[j+1].x>=.5 and uv[j+1].y<.5 and uv[j+2].x>=.5 and uv[j+2].y<.5,"individual source leaf triangle UV")
  check(leaf>30000,"dense retained source leaf geometry")
  counts.append([k,h,m,leaf])
 bank.free()
 var view:=SubViewport.new();view.own_world_3d=true;root.add_child(view)
 var world:=Node3D.new();view.add_child(world)
 var near:=MultiMeshInstance3D.new();var mm:=MultiMesh.new()
 mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=ART.medium(2);mm.instance_count=400
 var tint:=Color(.85,.92,.78,1.);var poses:Array[Transform3D]=[];var colors:=PackedColorArray()
 for i in mm.instance_count:
  var p:=Vector3(4.0*float(i%20),0.,4.0*float(i/20)) if i<6 else Vector3(180.+float(i)*11.,0.,-120.)
  # Three candidates close to the origin, the rest over a vast distant district.
  var pose:=Transform3D(Basis.IDENTITY,p);poses.append(pose);colors.append(tint)
  mm.set_instance_transform(i,pose);mm.set_instance_color(i,tint)
 near.multimesh=mm;world.add_child(near)
 ART.register_close(near,2,poses,colors)
 await process_frame;await process_frame
 var mgr:Node3D=view.get_meta(&"orom_tree_close_detail")
 mgr.set_process(false)
 mgr.update_at(Vector3(1.8,1.6,.2))
 var a:Dictionary=mgr.diagnostics()
 check(a.active==2 and a.peak==2,"at most two actual nearby stems promoted")
 check(a.near_entries_examined<=6,"only local spatial buckets examined; never scan 400 tree entries")
 var faded:=0
 for i in mm.instance_count:
  if mm.get_instance_color(i).a<.5:faded+=1
 if DisplayServer.get_name()!="headless":check(faded==2,"exact two corresponding medium instances suppressed")
 check(mgr.get_child_count()==2,"exactly two high visual nodes, no per-tree scene nodes")
 for node:Node in mgr.get_children():
  check(node is MultiMeshInstance3D and node.get_child_count()==0,"high representation contains no collider or gameplay body")
 mgr.update_at(Vector3(-50,1.6,-50.))
 await process_frame;await process_frame
 check(mgr.diagnostics().active==0,"left close region; no high detail remains")
 var restored:=true
 for i in mm.instance_count:
  if absf(mm.get_instance_color(i).a-1.)>.01:restored=false
 if DisplayServer.get_name()!="headless":check(restored,"all original medium instances restored")
 mgr.update_at(Vector3(1.8,1.6,.2))
 near.queue_free()
 await process_frame;await process_frame
 check(mgr.diagnostics().active==0 and mgr.diagnostics().registered_batches==0,"stream unload drops close assets, no dangling model")
 print("ANATOMICAL_TREE_SOURCE ",JSON.stringify(counts)," checks=",checks-errors,"/",checks," first=",JSON.stringify(a)," final=",JSON.stringify(mgr.diagnostics()))
 view.queue_free();await process_frame;quit(1 if errors else 0)
