extends SceneTree
## Full real streamed road art test. Inspect actual MultiMesh poses and native
## ground support without adding collision bodies or changing travel geometry.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
var ok:=0;var bad:=0
func _initialize()->void:run.call_deferred()
func ck(x:bool,why:String)->void:
 if x:ok+=1
 else:
  bad+=1
  if bad<12:printerr("MEADOW_ART FAIL ",why)
func run()->void:
 var w:=AREA.instantiate() as Node3D;root.add_child(w)
 var r:Node3D=w.corridor
 var layer:Node3D=w.route_context.landscape
 ck(layer.far_mesh[0].surface_get_material(0).get_shader_parameter("tree_atlas") is Texture2D and layer.far_mesh[1].surface_get_material(0).get_shader_parameter("tree_atlas") is Texture2D,"actual far species use textured silhouettes")
 ck(w.route_context._tree_mesh==layer.near_mesh[1],"old stock cone replaced by genuine shared poplar art")
 var records:Dictionary={};var left:=0;var right:=0;var herb:=0;var shrub:=0;var peak_batches:=0;var peak_instances:=0
 var floor_ok:=0;var floor_sample:=0;var min_gap:=INF
 var line:Node3D=r.get_node("RouteDistributionLine")
 for s in range(1000,6800,145):
  var where:Vector3=r.point_at(float(s))
  w.set_visit_focus(where);await physics_frame;await physics_frame
  var active_batches:=0;var active_instances:=0
  for road:Variant in r.roads.values():
   if not is_instance_valid(road):continue
   for mesh:Node in road.get_children():
    if not mesh.name.begins_with("Meadow_"):continue
    active_batches+=1
    var mm:MultiMesh=mesh.multimesh;active_instances+=mm.instance_count
    var parts:PackedStringArray=String(mesh.name).split("_")
    var kind:int=int(parts[2]);var authored:Array=mesh.get_meta("VerifiedMeadowPoses")
    for i in mm.instance_count:
     var pose:Transform3D=authored[i][0]
     var p:Vector3=pose.origin
     if p.distance_to(where)>119.:continue
     var key:=Vector3i(roundi(p.x*50.),roundi(p.z*50.),kind)
     if records.has(key):continue
     records[key]=true
     var near:Vector3=r.nearest(Vector2(p.x,p.z))
     var seg:=clampi(r.station.bsearch(near.x)-1,0,r.frames.size()-2)
     var d:Vector2=r.directions[seg];var center:Vector3=r.point_at(near.x)
     var sign_:float=d.dot(Vector2(p.x-center.x,p.z-center.z))
     if sign_<0.:left+=1
     else:right+=1
     herb+=int(kind==0);shrub+=int(kind==1)
     min_gap=minf(min_gap,near.z)
     ck(near.z>=5.35 if kind==0 else near.z>=12.5,"actual rooted clump remains outside road width")
     # Some candidate poses are rejected as plants never belong in projected
     # conductor or support footprints. Independently check actual accepted.
     var margin:float=pose.basis.x.length()*(.48 if kind==0 else .96)
     var q:=Vector2(p.x,p.z)
     var clear:=true
     for span:Dictionary in line.spans:
      var a:=Vector2(span.a.x,span.a.z);var b:=Vector2(span.b.x,span.b.z)
      if Rect2(a.min(b),a.max(b)-a.min(b)).grow(margin).has_point(q):
       if Geometry2D.get_closest_point_to_segment(q,a,b).distance_to(q)<margin-.001:clear=false;break
     for footing:Dictionary in line.placements:
      if q.distance_to(Vector2(footing.p.x,footing.p.z))<margin+.64-.001:clear=false;break
     ck(clear,"accepted meadow envelopes respect utility lines and concrete bases")
     if records.size()%61==0:
      var query:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.30,p-Vector3.UP*.30,1)
      var hit:=root.get_world_3d().direct_space_state.intersect_ray(query)
      floor_sample+=1
      floor_ok+=int(not hit.is_empty() and absf(hit.position.y-p.y)<.10)
  peak_batches=maxi(peak_batches,active_batches);peak_instances=maxi(peak_instances,active_instances)
 ck(herb>2500 and shrub>150 and left>1000 and right>1000,"meaningful accepted plant inventory on both sides")
 ck(floor_ok>=floor_sample*.98,"actual ground-support samples align with grass roots")
 print("MEADOW_ART ",JSON.stringify({"pass":ok,"fail":bad,"actual_unique":records.size(),"grass":herb,"shrubs":shrub,"left":left,"right":right,"minimum_offset":min_gap,"rays":floor_sample,"ground_ok":floor_ok,"resident_batches":peak_batches,"resident_instances":peak_instances,"grass_triangles":r.meadow.grass_mesh.surface_get_array_index_len(0)/3}))
 quit(0 if bad==0 else 1)
