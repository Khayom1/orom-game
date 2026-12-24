extends SceneTree
const TOWN=preload("res://game/chashmasor_town.gd")
const MAKER=preload("res://game/chashmasor_tree_mesh.gd")
const BANK=preload("res://assets/yozgand_real/anatomical_trees/civic_bank.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(msg)
func _initialize()->void:run.call_deferred()
func run():
 var town:=TOWN.new();root.add_child(town)
 town._body=StaticBody3D.new();town.add_child(town._body);town.matching_panj_prop_contacts=true
 town._groves(Callable())
 await physics_frame;await physics_frame
 var grove:Node3D=town.get_node("GroveRenderer")
 var bank:=BANK.resources()
 check(town._tree_points.size()==45 and town._body.get_child_count()==45,"all 45 original stems have one primitive / no other tree collider")
 var min_margin:=INF
 var real:=0
 for tree in town._tree_points.size():
  var pose:Transform3D=town._tree_points[tree]
  var expected:Dictionary=MAKER.lower_bark_cylinder(pose)
  var body:CollisionShape3D=town._body.get_child(tree)
  check(body.shape is CylinderShape3D and body.transform.is_equal_approx(expected.transform),"correct unscaled simple lower cylinder")
  check(absf(body.shape.radius-expected.radius)<.00001 and absf(body.shape.height-expected.height)<.00001,"actual primitive radius and cap")
  for mesh:ArrayMesh in [bank.high,bank.meshes[0]]:
   var a:=mesh.surface_get_arrays(0);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
   var ntri:=168 if mesh==bank.high else 28
   for y:float in [.24,.73,1.21,1.49]:
    var f:=y/5.32;var local:=Vector3(.15*sin(4.5*f)+.14*f*f,y,.05*cos(5.2*f)-.24*f*f)
    for j in 12:
     var xy:=Vector2.from_angle(TAU*j/12.)*.49;var outer:=local+Vector3(xy.x,0,xy.y)
     var rind:=INF
     for tri in ntri:
      var k:=tri*3;var hit:Variant=Geometry3D.segment_intersects_triangle(outer,local,v[ids[k]],v[ids[k+1]],v[ids[k+2]])
      if hit==null:hit=Geometry3D.segment_intersects_triangle(outer,local,v[ids[k]],v[ids[k+2]],v[ids[k+1]])
      if hit is Vector3:rind=minf(rind,(pose*outer).distance_to(pose*hit))
     var edge:=pose*outer;var center:=pose*local
     var ray=PhysicsRayQueryParameters3D.create(edge,center)
     var contact:=root.get_world_3d().direct_space_state.intersect_ray(ray)
     if not contact.is_empty() and contact.get("collider")==town._body:
      var owner:=town._body.shape_owner_get_owner(town._body.shape_find_owner(contact.shape))
      if owner==body:
       real+=1
       var margin:=edge.distance_to(contact.position)-rind;min_margin=minf(min_margin,margin)
       check(is_finite(rind) and margin>=-.007,"no invisible cylinder outside actual bark")
       continue
     check(false,"lower solid trunk ray")
  # Upper branch plane is deliberately pass-through, above the true core cap.
  var above:=pose*Vector3(.08,2.05,.03)
  var up_ray:=PhysicsRayQueryParameters3D.create(above+Vector3(.80,0,0),above-Vector3(.80,0,0))
  check(root.get_world_3d().direct_space_state.intersect_ray(up_ray).is_empty(),"above lower cap: no leaf/branch blocker")
 print("CIVIC_REAL_TREE ",checks-failures,"/",checks," actual_lower_rays=",real," min_visual_margin=",min_margin)
 town.queue_free();await process_frame;quit(1 if failures else 0)
