extends SceneTree
# Compare exact pre-change planner against candidate on native mapped cells,
# including camera azimuths, unknown-camera fallback, and preserved body/ranges.
const WORLD=preload("res://game/yozgand/yozgand_real.tscn")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(v:bool,label:String):
 checks+=1
 if not v:
  failures+=1
  if failures<=12:printerr("FOCUS_CACHE_FAIL ",label)
func original(l:Node3D,view:Vector4):
 l._view=view
 var work:=Vector2(l._last.x,l._last.z)
 var next:Dictionary={}
 var asked:Array=[]
 for key:Vector2i in l._cells:
  var gap:float=l._center(key).distance_to(work)
  if gap>=420. or l._safely_behind(l._center(key),gap,view):continue
  for kind in 5:
   if l.spots[key][kind].is_empty():continue
   if kind<2:
    if view!=Vector4.ZERO and gap>l.RANGES[kind].x+l.RANGE_PREFETCH_M:continue
    if not l.active.has(key) or l.active[key][kind]==null:continue
   elif gap>=154.:continue
   var id:=Vector3i(key.x,key.y,kind)
   next[id]=true
   if not l._high.has(id):asked.append([gap,id])
 for id:Vector3i in l._high.keys():
  if next.has(id):l._age.erase(id)
  elif not l._age.has(id):l._age[id]=l._grace_clock+l.VIEW_GRACE_SECONDS
 l._want=next
 asked.sort_custom(l._closer)
 l._asked=asked
 l._collect_expired()
func signature(l:Node3D)->Array:
 var out:Array=[]
 for n:MultiMeshInstance3D in l.find_children("*","MultiMeshInstance3D",true,false):
  out.append([str(n.get_path()),n.multimesh.instance_count,hash(n.multimesh.buffer),n.multimesh.mesh.get_instance_id(),n.cast_shadow,n.visibility_range_begin,n.visibility_range_end,n.custom_aabb])
 return out
func compare_current(l:Node3D,view:Vector4):
 original(l,view)
 var want:Dictionary=l._want.duplicate()
 var asked:Array=l._asked.duplicate(true)
 var ages:Dictionary=l._age.duplicate()
 l._plan(view)
 ck(l._want==want and l._asked==asked and l._age==ages,"exact required set / stable priority / expiry")
func run():
 var area:Node3D=WORLD.instantiate();root.add_child(area)
 ck(area.build_ok,"real mapped world loaded")
 var road:Node3D=area.corridor
 var ctx:Node3D=area.route_context
 var layers:Array=[ctx.landscape,ctx.country_verges]
 ck(layers.all(func(x):return is_instance_valid(x)),"both original landscape layers")
 var camera:=Camera3D.new();camera.fov=68.;camera.far=1500.;root.add_child(camera);camera.make_current()
 var locations:Array=[road.point_at(0.),road.point_at(1230.),road.point_at(3000.),road.point_at(5250.),road.point_at(7192.)]
 # Real mapped Dehbaland west neighborhood envelope, rather than synthetic station.
 if is_instance_valid(area.dehbaland_homes) and not area.dehbaland_homes.SITES.data.sites.is_empty():
  var b:Array=area.dehbaland_homes.SITES.data.sites[0].pad_center_xz;var c:=Vector2(b[0],b[1])
  locations.insert(1,Vector3(c.x,area.visit_floor_at(c.x,c.y),c.y))
 var old_samples:=0
 var new_samples:=0
 var hits:=0
 var raw_usec:=0
 var cached_usec:=0
 var per_layer:Array=[]
 for point:Vector3 in locations:
  area.set_visit_focus(point)
  await physics_frame;await physics_frame
  # Current real view at each focus. Use camera orientation path whose
  # quantized plan is the same path used by the native runtime.
  camera.global_position=point+Vector3(0,1.75,0)
  for l:Node3D in layers:
   l._last=point
   l._refresh_coarse(Vector2(point.x,point.z))
   var entries:Array=l._near_records(Vector2(point.x,point.z))
   var expected:Array=[]
   for key:Vector2i in l._cells:
    var center:Vector2=l._center(key);var gap:=center.distance_to(Vector2(point.x,point.z))
    if gap<420.:expected.append([gap,key,center])
   ck(entries==expected,"exact ordered near records; original radius")
   var view_list:Array=[Vector4.ZERO]
   for angle in range(0,360,6):
    var yaw:=deg_to_rad(float(angle))
    camera.rotation=Vector3(-.075,yaw,0.)
    view_list.append(l._camera_view())
   var pre:=signature(l)
   var n0:int=l._candidate_distance_checks
   var h0:int=l._candidate_hits
   for view:Vector4 in view_list:compare_current(l,view)
   ck(signature(l)==pre,"exact resident native buffers, shadows, bounds and ranges")
   # Alternating same-process full planner microbenchmark, no extra geometry
   # is realized by either path; neither alters visibility or tier selection.
   var old:Array=[];var fresh:Array=[]
   for round_i in 5:
    for candidate:bool in ([false,true] if round_i%2==0 else [true,false]):
     var t:=Time.get_ticks_usec()
     for repeat in range(4):
      for view:Vector4 in view_list:
       if candidate:l._plan(view)
       else:original(l,view)
     var elapsed:=Time.get_ticks_usec()-t
     if candidate:fresh.append(elapsed)
     else:old.append(elapsed)
   old.sort();fresh.sort();raw_usec+=old[2];cached_usec+=fresh[2]
   old_samples+=l._cells.size()*view_list.size()*21
   new_samples+=l._candidate_distance_checks-n0
   hits+=l._candidate_hits-h0
   ck(l._near_candidates.size()<=l._cells.size() and l._candidate_distance_checks==n0,"same-focus turns do not re-evaluate static distances")
   per_layer.append({"focus":str(point),"cells":l._cells.size(),"near":entries.size(),"median_old_us":old[2],"median_cached_us":fresh[2]})
  var floor_hit:=area.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*12.,point-Vector3.UP*12.,1))
  ck(not floor_hit.is_empty(),"original mapped floor remains present")
 var actual_checks:=0
 for l:Node3D in layers:actual_checks+=l._candidate_distance_checks
 ck(hits>1000 and new_samples==0,"repeated view-only queries use bounded candidate cache")
 print("LANDSCAPE_FOCUS_NATIVE ",JSON.stringify({"checks":checks,"failures":failures,"locations":locations.size(),"candidate_hits":hits,"legacy_distance_evals_for_compared_plans":old_samples,"candidate_distance_evals_same_focus":new_samples,"total_candidate_distance_evals_including_movement":actual_checks,"sum_alternating_median_original_us":raw_usec,"sum_alternating_median_candidate_us":cached_usec,"detail":per_layer}))
 area.queue_free();camera.queue_free();await process_frame;await process_frame;quit(int(failures>0))
