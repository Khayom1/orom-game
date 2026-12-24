extends SceneTree
## Native geometry and collision readback. No tests or switching UI in gameplay.
const REGION=preload("res://game/yozgand/yozgand_real.tscn")
const PANJ=preload("res://game/yozgand/panj-quarter.json")
const YOZ=preload("res://game/yozgand/yozgand.json")
var checks:=0
var bad:=0
func check(ok:bool,why:String)->void:
 checks+=1
 if not ok:bad+=1;printerr("FAIL_STREET_FITTINGS ",why)
func _initialize()->void:run.call_deferred()
func line_distance(p:Vector2,points:Array)->float:
 var v:=INF
 for i in range(1,points.size()):
  var a:=Vector2(points[i-1][0],points[i-1][1]);var b:=Vector2(points[i][0],points[i][1])
  if a!=b:v=minf(v,p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)))
 return v
func run()->void:
 var g:Node3D=REGION.instantiate();root.add_child(g)
 for i in 500:
  await physics_frame
  if g.build_ok:break
 check(g.build_ok,"district builds")
 var node=g.get_node_or_null("SettlementStreetLanterns")
 if not node:printerr("No fitted layer");quit(1);return
 var map:Dictionary={}
 for r:Dictionary in PANJ.data.roads+YOZ.data.roads:map[r.id]=r
 var shapes:=0;var zone:Dictionary={};var smallest:=INF;var min_delta:=INF
 for c:Node3D in node.get_children():
  if c is MeshInstance3D:continue
  var b:StaticBody3D=c.get_node("VisibleGalvanisedShafts")
  shapes+=b.get_shape_owners().size()
  var ii:MultiMeshInstance3D=c.get_node("ShadedLanterns")
  check(ii.multimesh.mesh==node.MESH,"shared geometry")
  check(ii.multimesh.instance_count==b.get_shape_owners().size(),"exact solid count")
  check(not ii.is_processing() and not ii.is_physics_processing(),"no per-pole script")
 var space:=g.get_world_3d().direct_space_state
 for it:Dictionary in node.admitted:
  var s:Dictionary=it.record;zone[s.zone]=zone.get(s.zone,0)+1
  var tf:Transform3D=it.world;var origin:=tf.origin;var p:=Vector2(origin.x,origin.z)
  var road:Dictionary=map[s.way];var off:=line_distance(p,road.points)
  var gap:=off-float(road.width_m)*.5;smallest=minf(smallest,gap)
  check(gap>=2.62,"pedestrian/road clearance "+s.way)
  var head:=tf*Vector3(1.95,7.2,0)
  check(line_distance(Vector2(head.x,head.z),road.points)<off-1.89,"arm faces road")
  if s.label>=0:
   var names=["кӯчаи Акбар Шарифи","кӯчаи Саъди Шерози","кӯчаи Садриддин Айнӣ","кӯчаи Айнӣ"]
   check(names[int(s.label)]==road.osm_name,"mapped street label")
  # Same shaft must respond to the player's physical layer. No boxes placed on roads.
  var a:=origin+Vector3(.4,1.2,0)
  var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(a,origin+Vector3(-.4,1.2,0),1))
  check(not hit.is_empty() and hit.collider.name=="VisibleGalvanisedShafts","shaft hit matches art")
  for other:Dictionary in node.admitted:
   if other!=it:min_delta=minf(min_delta,origin.distance_to(other.world.origin))
 check(shapes==node.admitted.size(),"one slender solid per visible pole")
 check(zone.get("panj",0)>20 and zone.get("yozgand",0)>=10,"two actual settlements")
 check(node.find_children("*","Light3D",true,false).is_empty(),"no daylight GPU light sources")
 check(node.get_child_count()<node.admitted.size(),"instances spatially grouped")
 check(min_delta>25.,"no repeated/overlapping fixtures")
 print("STREET_FITTINGS_NATIVE checks=",checks," failed=",bad," zone=",zone," logical=",node.SITES.data.sites.size()," rejected=",node.rejected," labels=",node.signs," batches=",node.batches," cells=",node.get_child_count()," narrowest_outer_road_clear_m=",smallest," min_neighbor_m=",min_delta)
 g.queue_free();await process_frame;quit(0 if bad==0 else 1)
