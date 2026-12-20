extends "res://qa/yozgand_world_physics_stress.gd"
## Independent native center/each tire-line support and headroom probes, full
## 3.12 km network. Teleport-based samples separate from continuous travel QA.
const WEST=preload("res://game/yozgand/west_neighborhood.gd")
var fails:Array=[]
var height_error:=0.
var points:=0
var clear:=0
var supported_wheels:=0
var street_contacts:=0
var worn_tire:=0
func xv(p:Array)->Vector2:return Vector2(p[0],p[1])
func verify_pages(w:Node3D,focus:Vector3)->void:
 w.update_focus(focus)
 for i in 900:
  if not w.is_processing():break
  await process_frame
func run()->void:
 if not check(await mount_solo(),"native title -> Solo -> current district"):quit(1);return
 var w=world.west_neighborhood
 check(w!=null and w.DATA.data.buildings.size()==239 and w.DATA.data.roads.size()==10,"239 sealed footprints, 10 streets loaded from export")
 var body_count:=0;var faces:=0;var base_surfaces:=0
 for obj in w.envelope.get_children():
  if obj is StaticBody3D:body_count+=1;faces+=obj.get_child(0).shape.get_faces().size()/3
  elif obj is MeshInstance3D:base_surfaces+=obj.mesh.get_surface_count()
 check(body_count==33 and faces==9491 and base_surfaces==57,"persistent envelope/road geometry, exact sealed collision batches")
 var direct:=world.get_world_3d().direct_space_state
 var shape:=BoxShape3D.new();shape.size=Vector3(1.92,1.31,2.7)
 var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.collision_mask=1;q.margin=.01
 var contact=preload("res://game/yozgand/world_contact.gd").for_world(world)
 for row:Dictionary in WEST.DATA.data.roads:
  for j in range(1,row.points.size()):
   var a:=xv(row.points[j-1]);var b:=xv(row.points[j]);var dir:=a.direction_to(b);var normal:=Vector2(-dir.y,dir.x);var n:=maxi(1,ceili(a.distance_to(b)/3.))
   var mid:=a.lerp(b,.5);world.set_visit_focus(Vector3(mid.x,0,mid.y));await ticks(2)
   for u in range(n):
    var p:=a.lerp(b,(u+.5)/n);points+=1;var gy:float=world.visit_floor_at(p.x,p.y)
    var here:=Vector3(p.x,gy,p.y);var up:=Vector3.UP;var basis:=Basis.looking_at(Vector3(dir.x,0,dir.y),up)
    q.transform=Transform3D(basis,here+up*.91)
    var hit:=direct.intersect_shape(q,1)
    if hit.is_empty():clear+=1
    elif fails.size()<16:fails.append([row.id,"headroom",p,str(hit[0].collider.get_path())])
    var material = contact.tire_surface_at(here)
    if material==&"gravel":street_contacts+=1
    for lat:float in [-.87,0.,.87]:
     var v:=p+normal*lat;var y:float=world.visit_floor_at(v.x,v.y)
     var top:=Vector3(v.x,y+1.35,v.y)
     var ground:=direct.intersect_ray(PhysicsRayQueryParameters3D.create(top,top-up*2.0,1))
     if not ground.is_empty():
      var e:=absf(ground.position.y-y);height_error=maxf(height_error,e)
      if e<=.17 and ground.normal.y>.90:supported_wheels+=1;continue
     if fails.size()<16:fails.append([row.id,"support",v])
 check(fails.is_empty() and supported_wheels==3*points and clear==points,"three floor lines and stock-sized car clearance across every added street")
 check(street_contacts>=points*.97,"gravel tire profile matches visible western lanes (mapped joins can be asphalt)")
 # Stand at a western junction until pending pages settle; no promises about
 # physical-device frame-time arise from this software-loader test.
 var road1:Dictionary=WEST.DATA.data.roads[2];var pp:=xv(road1.points[5])
 var f:=Vector3(pp.x,0,pp.y)
 await verify_pages(w,f)
 var near_count:int=w.active.size()
 check(not w.is_processing() and w.failed.is_empty() and near_count>0 and near_count<w.pages.size(),"only local facade pages settle, then no idle processing")
 w.update_focus(Vector3(2840,0,5532));await verify_pages(w,Vector3(2840,0,5532))
 check(not w.is_processing() and w.active.is_empty(),"all expensive details unload at Panj, with no work while idle")
 await verify_pages(w,f)
 check(w.active.size()==near_count and w.failed.is_empty(),"return restores the same neighborhood detail set")
 var minmap=game.session.get("district_minimap")
 print("WEST_NETWORK ",JSON.stringify({"road_m":WEST.MANIFEST.data.road_m,"roads":10,"source_outlines":239,"headroom_pass":clear,"samples":points,"ground_ok":supported_wheels,"ground_tests":points*3,"peak_height_error_m":height_error,"gravel":street_contacts,"shell_batches":body_count,"shell_collision_triangles":faces,"near_pages_at_test_junction":near_count,"total_pages":w.pages.size(),"peak_active_pages":w.peak_pages,"failures":fails}))
 game.return_to_menu();await ticks(8);print("WEST_CHECKS ",checks-failures,"/",checks);quit(1 if failures else 0)
