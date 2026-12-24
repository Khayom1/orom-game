extends SceneTree
## Real project terrain, shared native triangle support, final station and
## road cross-section comparison plus deterministic authored assembly guards.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const ROAD=preload("res://game/yozgand/route_corridor.gd")
const ROUTE=preload("res://game/yozgand/route.json")
const DEM=preload("res://game/yozgand/corridor-dem.json")
const MAP=preload("res://game/yozgand/yozgand.json")
var passed:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,tag:String)->void:
 if ok:passed+=1
 else:
  failed+=1
  if failed<=16:printerr("COUNTRY_RELIEF_FAIL ",tag)
func run()->void:
 var w:=AREA.instantiate() as Node3D;root.add_child(w)
 for i in 8:await physics_frame
 if not w.build_ok:ck(false,"real world built");quit(1);return
 var r:Node3D=w.corridor;var ref:=ROAD.new();root.add_child(ref)
 var manifest:Dictionary=ROUTE.data.duplicate(true);manifest.erase("schema")
 ck(ref.setup(manifest,r.native_elevation,MAP.data.roads,DEM.data),"unmodified control route")
 ref.terrain_modifier=r.terrain_modifier
 ck(r.scenic_offsets.size()>1000 and ref.scenic_offsets.is_empty(),"illustrative contours deploy only on mapped route")
 ck(r.frames==ref.frames and r.station==ref.station and r.widths==ref.widths and r.visible_interval==ref.visible_interval and r.directions==ref.directions,"identical complete centerline, paint stationing and widths")
 var low:=INF;var high:=-INF;var high_rise:=0.;var high_fall:=0.;var unchanged:=0
 for i in r.frames.size():
  var p:Vector3=r.frames[i];low=minf(low,p.y);high=maxf(high,p.y)
  var r1:PackedVector3Array=r._ring(i);var r0:PackedVector3Array=ref._ring(i)
  # Only seven shared cross-section vertices are ever emitted per frame.
  if r1==r0:unchanged+=1
  else:ck(false,"changed road support ring %d"%i)
  if i>0:
   var g:float=float(p.y-r.frames[i-1].y)/(r.station[i]-r.station[i-1])
   high_rise=maxf(high_rise,g);high_fall=minf(high_fall,g)
 ck(unchanged==r.frames.size(),"all actual road-ring vertices identical including stitched shoulders")
 var layer:Node3D=w.route_context.country_verges
 ck(is_instance_valid(layer) and layer.stats.selected_stems==193 and layer.stats.ground_clumps==2748 and layer.stats.unsafe_runtime_rejections==0,"all new native plants deployed from manifest")
 ck(layer.near_mesh[0]==w.route_context.landscape.near_mesh[0] and layer.near_mesh[4]==w.route_context.landscape.near_mesh[4],"real shared meshes, no extra GPU assets for plants")
 ck(layer.stats.by_window["supplementary_verges"]==[29,34,1000,1014,734],"preserve the earlier 63 stems and every earlier understory group")
 ck(layer.stats.by_window["garden_shelterbelts"]==[98,32,0,0,0],"real native shared orchard/poplar inventory for the new margin layer")
 var plants:=0; var closest:=INF
 for cell:Vector2i in layer.spots:
  for k in 5:
   for row:Array in layer.spots[cell][k]:
    var p:=Vector2(row[1],row[2]);var n:Vector3=r.nearest(p)
    plants+=1;closest=minf(closest,n.z)
    ck(n.z>=(16.0 if k<2 else 12.9) and n.z<=85.1 and is_finite(r.base_height(p)),"vegetation clear of carriage, shoulder and utility zone")
 var controls:=0;var min_delta:=0.;var max_delta:=0.;var gap_min:=INF;var ray_points:Array=[]
 for key:Vector2i in r.scenic_offsets:
  var p:Vector2=Vector2(key)*r.GRID;var delta:float=r.base_height(p)-ref.base_height(p)
  controls+=1;gap_min=minf(gap_min,r.nearest(p).z)
  min_delta=minf(min_delta,delta);max_delta=maxf(max_delta,delta)
  ck(is_equal_approx(delta,float(r.scenic_offsets[key])) and r.nearest(p).z>=38.,"terrain/control/sampler equality at off-road grid vertex")
  if controls%67==0:ray_points.append(p)
 ck(max_delta>=3.0 and min_delta<-.5,"varied low shelves and swales, not mountain terrain")
 for p:Vector2 in ray_points:
  var y:float=r.base_height(p);var roadp:Vector3=r.point_at(r.nearest(p).x);w.set_visit_focus(roadp)
  await physics_frame;await physics_frame
  var query:=PhysicsRayQueryParameters3D.create(Vector3(p.x,y+.4,p.y),Vector3(p.x,y-.4,p.y),1)
  var hit:=root.get_world_3d().direct_space_state.intersect_ray(query)
  ck(not hit.is_empty() and absf(hit.position.y-y)<.08,"visual terrain matches native solid floor at "+str(p))
  ck(layer.active.size()<=layer.resident_cap,"bounded supplementary stream")
 print("COUNTRY_RELIEF ",JSON.stringify({"pass":passed,"fail":failed,"road_frames":r.frames.size(),"unchanged_rings":unchanged,"route_m":r.length_m,"route_min_y":low,"route_max_y":high,"max_grade":r.max_grade,"max_rise":high_rise,"max_fall":high_fall,"terrain_controls":controls,"terrain_delta_min":min_delta,"terrain_delta_max":max_delta,"nearest_modified_grid_to_road_m":gap_min,"terrain_support_rays":ray_points.size(),"new_plants":plants,"plant_min_offset_m":closest,"mineral_clusters":ROAD.SCENIC_RECIPE.data.stone_groups.size()}))
 quit(1 if failed>0 else 0)
