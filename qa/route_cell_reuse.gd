extends SceneTree
## Actual mapped district, exact stream distances, contact bodies and real
## mesh arrays. Same workload runs against the baseline and candidate.
const WORLD=preload("res://game/yozgand/yozgand_real.tscn")
var checks:=0
var errors:=0
var route_time:Array=[]
var world_time:Array=[]
var ground_samples:=0
var world:Node3D
var route:Node3D
var signatures:Array=[]
var past_ids:Dictionary={}
var reused:=0
var remounted:=0
var base_stats:Dictionary={}
var route_ticks:int=0
func cpu_ticks()->int:
 # Native Linux process CPU, independent of OS scheduling pauses. Test only.
 if OS.get_name()!="Linux":return -1
 var stat:=FileAccess.get_file_as_string("/proc/self/stat")
 if stat.is_empty():return -1
 var a:=stat.substr(stat.rfind(")")+2).split(" ",false)
 return int(a[11])+int(a[12]) if a.size()>12 else -1
func _initialize():run.call_deferred()
func check(v:bool,label:String):
 checks+=1
 if not v:errors+=1
 if not v and errors<=12:printerr("STREAM_FAIL ",label)
func frames(n:int):
 for _i in n:await process_frame
func expected_ground(at:Vector3)->Dictionary:
 var p:=Vector2(at.x,at.z);var k:=Vector2i(floori(p.x/route.TILE),floori(p.y/route.TILE))
 var radius:=ceili(route.RENDER_RANGE/route.TILE);var want:Dictionary={}
 for j:int in range(k.y-radius,k.y+radius+1):
  for i:int in range(k.x-radius,k.x+radius+1):
   if route.native_elevation.is_valid() and i>=-4 and i<4 and j>=-4 and j<4:continue
   var q:=Vector2i(i,j);var b:=Rect2(i*route.TILE,j*route.TILE,route.TILE,route.TILE)
   var d:=p.distance_to(p.clamp(b.position,b.end))
   if d<=route.RENDER_RANGE:want[q]=d
 return want
func signature(active:Dictionary,prefix:String)->Array:
 var out:Array=[];var keys:=active.keys();keys.sort()
 var alive:Dictionary={}
 for k:Variant in keys:
  var n:=active[k] as MeshInstance3D
  if n==null:out.append([str(k),0]);continue
  var key:String=prefix+str(k)
  var mesh:=n.mesh
  out.append([str(k),hash(mesh.surface_get_arrays(0)),n.get_child_count()-int(n.has_node("Support"))])
  if not past_ids.has(key):past_ids[key]=[n.get_instance_id(),true]
  elif not past_ids[key][1]:
   remounted+=1
   if past_ids[key][0]==n.get_instance_id():reused+=1
   past_ids[key]=[n.get_instance_id(),true]
  alive[key]=true
 for key:String in past_ids.keys():
  if key.begins_with(prefix) and not alive.has(key):past_ids[key][1]=false
 return out
func percentile(a:Array,f:float)->float:
 var b:=a.duplicate();b.sort();return b[clampi(ceili(f*b.size())-1,0,b.size()-1)]/1000.
func wait_pages(pages:Node3D)->void:
 for _i in 400:
  if pages.queued.is_empty() and pages.read_index<0:break
  await process_frame
func page_check(pages:Node3D)->Dictionary:
 # The real western facade asset layer: find a small reversible movement
 # that retires at most two old pages across its existing enter/leave bands.
 var boxes:Array=pages.boxes
 var a:=Vector2.ZERO;var b:=Vector2.ZERO;var lost:Array=[];var found:=false
 for box:Rect2 in boxes:
  if found:break
  var x:=box.get_center()
  for dir:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
   if found:break
   for delta:float in [90.,110.,130.,150.,180.]:
    var y:=x+dir*delta
    var z:Array=[]
    for i:int in boxes.size():
     if pages._dist2(i,x)<=pages.ENTER_M*pages.ENTER_M and pages._dist2(i,y)>pages.LEAVE_M*pages.LEAVE_M:z.append(i)
    if z.size()>=1 and z.size()<=2:a=x;b=y;lost=z;found=true;break
 check(found,"real facade boundary crossover")
 if not found:return {}
 # Independent scene direct focus (no actor/gameplay mutation).
 pages.update_focus(Vector3(a.x,0,a.y));await wait_pages(pages)
 var prev:Dictionary={}
 for i:int in lost:
  if pages.active.has(i):prev[i]=pages.active[i].get_instance_id()
 check(prev.size()==lost.size(),"actual facade pages loaded before transition")
 var ta:=Time.get_ticks_usec()
 pages.update_focus(Vector3(b.x,0,b.y));await wait_pages(pages)
 for i:int in lost:check(not pages.active.has(i),"inactive facade outside retention radius")
 var tb:=Time.get_ticks_usec()
 pages.update_focus(Vector3(a.x,0,a.y));await wait_pages(pages)
 var tc:=Time.get_ticks_usec();var hits:=0
 for i:int in lost:
  check(pages.active.has(i),"return rematerializes exact facade")
  if pages.active.has(i) and pages.active[i].get_instance_id()==prev.get(i,-1):hits+=1
 var details={"lost":lost.size(),"reused":hits,"leave_ms":(tb-ta)/1000.,"return_ms":(tc-tb)/1000.,"cache_peak":pages.get("peak_cached"),"read_count":pages.get("read_count"),"prefetch_reads":pages.get("prefetch_reads")}
 if pages.get("hot")!=null:
  for n:Node3D in pages.hot.values():check(not n.is_inside_tree(),"inactive cached town page has no scene-tree work")
 return details
func run():
 world=WORLD.instantiate();root.add_child(world);route=world.corridor
 check(world.build_ok and route.length_m>7190.,"actual world route")
 # Same repeat workload and both settlements. 80–160 m changes exercise
 # realistic boundary crossings, then reverse and traverse a fresh segment.
 var stations:Array=[2700.,2830.,2960.,2830.,2700.,2830.,2960.,3100.,2960.,2830.,2700.,4200.,4340.,4200.,4340.,4200.,5600.,5740.,5600.,5740.,5600.,6950.,7080.,7192.]
 for st:float in stations:
  var pt:Vector3=route.point_at(st)
  var tick0:=cpu_ticks();var start:=Time.get_ticks_usec();route.set_focus(pt);var mid:=Time.get_ticks_usec();var tick1:=cpu_ticks()
  if tick0>=0 and tick1>=tick0:route_ticks+=tick1-tick0
  world.set_visit_focus(pt);world_time.append(Time.get_ticks_usec()-mid);route_time.append(mid-start)
  await physics_frame;await physics_frame
  var want:=expected_ground(pt)
  check(want.size()==route.fields.size(),"same exact active ground count")
  for k:Vector2i in want:
   check(route.fields.has(k),"same exact active ground tile")
   if route.fields.has(k):
    var tile:Node3D=route.fields[k]
    check(tile.has_node("Support")== (float(want[k])<=route.SOLID_RANGE),"support exists only at original physical radius")
  var p:=Vector2(pt.x,pt.z)
  for i:int in route.roads.keys():
   check(route._rect_dist(p,route.cell_bounds[i])<=route.RENDER_RANGE+65.,"existing road render hysteresis")
   var n:=route.roads[i] as MeshInstance3D
   if n!=null and route.get("stream_stats")!=null:
    check(not n.has_node("Support") or route._rect_dist(p,route.cell_bounds[i])<=route.SOLID_RANGE,"no old colliders outside physical road distance")
  for c:Vector3 in [pt,route.point_at(st+12.)]:
   var ray:=PhysicsRayQueryParameters3D.create(c+Vector3.UP*8.,c-Vector3.UP*9.,1)
   var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
   check(not hit.is_empty() and absf(hit.position.y-c.y)<.60,"real road ground present after transition")
   ground_samples+=1
  signatures.append([st,signature(route.roads,"r"),signature(route.fields,"f")])
  var context:Node3D=world.route_context
  if context.get("bin_reuse")!=null:
   check(context.bin_reuse.size()<=context.BIN_REUSE_LIMIT,"bounded background cache")
   for n:Node3D in context.bin_reuse.values():
    check(not n.is_inside_tree(),"cached background buildings leave the scene tree")
    for body:StaticBody3D in n.find_children("*","StaticBody3D",true,false):
     check(not PhysicsServer3D.body_get_space(body.get_rid()).is_valid(),"no cached building physics space")
  if route.get("_road_reuse")!=null:
   check(route._road_reuse.size()<=route.ROAD_REUSE_LIMIT and route._field_reuse.size()<=route.FIELD_REUSE_LIMIT,"bounded detached route cache")
   for bag:Dictionary in [route._road_reuse,route._field_reuse]:
    for n:Node3D in bag.values():check(not n.is_inside_tree() and not n.has_node("Support"),"cached geometry is invisible and nonphysical")
 if route.get("stream_stats")!=null:base_stats=route.stream_stats.duplicate()
 var context_stats:Dictionary={"bin_builds":world.route_context.get("bin_builds"),"bin_reused":world.route_context.get("bin_reused")}
 var page:=await page_check(world.west_neighborhood)
 if not DisplayServer.get_name()=="headless":
  print("STREAM_RENDER ",root.size)
 var result={"checks":checks,"failures":errors,"route_p50_ms":percentile(route_time,.50),"route_p95_ms":percentile(route_time,.95),"route_total_ms":float(route_time.reduce(func(a,b):return a+b,0))/1000.,"other_world_focus_p95_ms":percentile(world_time,.95),"remounts":remounted,"same_node_reused":reused,"ground_rays":ground_samples,"route_stats":base_stats,"context_stats":context_stats,"route_cpu_ticks":route_ticks,"pages":page}
 var dest:=OS.get_environment("STREAM_OUT")
 if not dest.is_empty():
  var f:=FileAccess.open(dest+".json",FileAccess.WRITE);f.store_string(JSON.stringify(result));f.close()
  var g:=FileAccess.open(dest+"-geometry.json",FileAccess.WRITE);g.store_string(JSON.stringify(signatures));g.close()
 print("ROUTE_REUSE ",JSON.stringify(result))
 world.queue_free();await frames(3);quit(int(errors>0))
