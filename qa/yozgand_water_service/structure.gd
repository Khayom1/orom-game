extends SceneTree
const Water=preload("res://assets/panj_yozgand/water/water.tscn")
var checks:=0;var failed:Array=[]
func ck(ok:bool,label:String):
 checks+=1
 if not ok:failed.append(label)
func _initialize():run.call_deferred()
func run():
 var w:=Water.instantiate() as Node3D;root.add_child(w);await physics_frame;await physics_frame
 var body=w.get_node("Static");var shape_digest:=[]
 for c:CollisionShape3D in body.get_children():shape_digest.append([str(c.transform),str((c.shape as BoxShape3D).size)])
 ck(shape_digest.size()==28,"all 28 original shapes")
 var q=PhysicsShapeQueryParameters3D.new();var cap=CapsuleShape3D.new();cap.radius=.28;cap.height=1.72;q.shape=cap;q.collision_mask=1;q.margin=.001
 var state=w.get_world_3d().direct_space_state
 var markers=["AccessJoin","Gate","Approach","PublicPad","UsePoint","TapNorth","TapSouth"]
 for key in markers:ck(w.has_node("Anchors/"+key),"source anchor "+key)
 var points:Array[Vector3]=[]
 for key in markers:points.append(w.get_node("Anchors/"+key).global_position)
 for j in range(1,points.size()):
  for i in 11:
   var foot=points[j-1].lerp(points[j],i/10.);q.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*.9)
   ck(state.intersect_shape(q,1).is_empty(),"standing aisle %s:%d"%[markers[j],i])
 # Existing ground grate is flush. No raised bowl consumes the public pail space.
 var pail=SphereShape3D.new();pail.radius=.14;q.shape=pail
 for z in [-3.93,-2.87,-1.81]:
  for h in [.20,.35,.50,.65,.80,.95]:
   q.transform=Transform3D(Basis.IDENTITY,Vector3(.737,h,z));ck(state.intersect_shape(q,1).is_empty(),"fill clearance")
 var mesh_nodes=w.get_node("Visuals").find_children("*","MeshInstance3D",true,false)
 if w.get_node("Visuals") is MeshInstance3D:mesh_nodes.push_front(w.get_node("Visuals"))
 var tri:=0;var surf:=0
 for n:MeshInstance3D in mesh_nodes:
  surf+=n.mesh.get_surface_count()
  for k in n.mesh.get_surface_count():tri+=n.mesh.surface_get_array_index_len(k)/3
 ck(surf in [1,2] and tri==4494,"4,494 triangles, isolated service material")
 ck(str(w.get_meta("site_name_tg"))=="Оби нӯшокӣ","original drinking water identity")
 print("WATER_STRUCT ",JSON.stringify({"checks":checks,"failures":failed,"collider_signature":JSON.stringify(shape_digest).sha256_text(),"triangles":tri,"draw_surfaces":surf}))
 w.queue_free();await physics_frame;await process_frame;quit(1 if failed else 0)
