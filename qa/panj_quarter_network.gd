extends "res://qa/yozgand_world_physics_stress.gd"
## Stock title and native streamed collision; sample all added Panj street spans
## independently of the mesh generator. Supports and obstructions are distinct.
const Q=preload("res://game/yozgand/panj-quarter.json")
func xy(a:Array)->Vector2:return Vector2(a[0],a[1])
func settle(q:Node3D,at:Vector3)->void:
 world.set_visit_focus(at)
 for i in 850:
  if not q.pending and is_instance_valid(q.cells) and not q.cells.is_processing():break
  await process_frame
 await ticks(3)
func run()->void:
 if not check(await mount_solo(),"stock title touch -> Solo"):quit(1);return
 var layer=world.panj_quarter
 check(not layer.pending and not is_instance_valid(layer.cells),"Panj assets absent while in Yozgand")
 var space:=world.get_world_3d().direct_space_state
 var c:=xy(Q.data.center)
 var end:=Vector3(c.x,world.visit_floor_at(c.x,c.y),c.y)
 # The actor remains in the world so real production focus/physics are exercised.
 place(end+Vector3.UP*.12);await settle(layer,end)
 if not check(is_instance_valid(layer.cells) and layer.cells.envelope!=null and not layer.failed,"Panj street and sealed shell envelope actually loaded"):quit(1);return
 check(world.valid_visit_position(end+Vector3.RIGHT*345.) and not world.valid_visit_position(end+Vector3.RIGHT*425.),"new city ground boundary is finite, 350 m not all Panj")
 var shape:=BoxShape3D.new();shape.size=Vector3(1.92,1.30,2.55)
 var head:=PhysicsShapeQueryParameters3D.new();head.shape=shape;head.collision_mask=1;head.margin=.01
 var contact=preload("res://game/yozgand/world_contact.gd").for_world(world)
 var fit:=0;var wheels:=0;var total:=0;var material_match:=0;var settled:=0;var max_y:=0.;var steep:=0.
 var blockers:Dictionary={};var unsupported:Dictionary={};var samples:Array=[]
 for row:Dictionary in Q.data.roads+Q.data.game_access:
  var expected:StringName=&"dry_asphalt" if row.game_paved else (&"packed_dirt" if row.kind=="service" else &"gravel")
  for j in range(1,row.points.size()):
   var a:=xy(row.points[j-1]);var b:=xy(row.points[j]);var d:=a.direction_to(b);var normal:=Vector2(-d.y,d.x)
   var m:=a.lerp(b,.5);var f:=Vector3(m.x,world.visit_floor_at(m.x,m.y),m.y)
   # Move the player's setup point a few metres off the sampled roadway so
   # visits keep active the actual corridor ground cells under the street.
   var outside:=m+normal*4.9
   place(Vector3(outside.x,world.visit_floor_at(outside.x,outside.y)+.12,outside.y))
   await settle(layer,f)
   var count:=maxi(1,ceili(a.distance_to(b)/3.))
   for u in count:
    var p:=a.lerp(b,(u+.5)/count);var y:float=world.visit_floor_at(p.x,p.y);total+=1
    var at:=Vector3(p.x,y,p.y)
    if world.valid_visit_position(at):settled+=1
    if contact.tire_surface_at(at)==expected:material_match+=1
    head.transform=Transform3D(Basis.looking_at(Vector3(d.x,0,d.y),Vector3.UP),at+Vector3.UP*.91)
    var h:=space.intersect_shape(head,1)
    if h.is_empty():fit+=1
    else:
     var path:=str(h[0].collider.get_path());blockers[path]=int(blockers.get(path,0))+1
     if samples.size()<25:samples.append([row.id,"blocker",p,path])
    for s:float in [-.87,0.,.87]:
     var v:=p+normal*s;var yy:float=world.visit_floor_at(v.x,v.y)
     var top:=Vector3(v.x,yy+1.35,v.y)
     var ground:=space.intersect_ray(PhysicsRayQueryParameters3D.create(top,top-Vector3.UP*2.2,1))
     if not ground.is_empty():
      var dy:=absf(ground.position.y-yy);max_y=maxf(max_y,dy)
      steep=maxf(steep,acos(clampf(ground.normal.y,-1.,1.)))
      if dy<=.20 and ground.normal.y>.90:wheels+=1;continue
     unsupported[row.id]=int(unsupported.get(row.id,0))+1
     if samples.size()<25:samples.append([row.id,"ground",v,yy,str(ground.get("position",""))])
 check(fit==total and wheels==3*total,"every new town road has three tire-line ground supports and full vehicle headroom")
 check(settled==total and material_match>=total*.98,"mapped street within playable region, accurate contact material")
 var peaks:int=layer.cells.peak_pages
 var errors:int=layer.cells.failed.size()
 check(errors==0 and peaks<layer.cells.pages.size(),"near assets stream without loading whole city")
 var village:Vector3=world.arrival_marker();place(village)
 await ticks(5)
 check(not layer.pending and not is_instance_valid(layer.cells),"Panj base and detail completely released on village return")
 print("PANJ_QUARTER_QA ",JSON.stringify({"source_roads":Q.data.roads.size(),"modeled_connectors":Q.data.game_access.size(),"new_outlines":Q.data.buildings.size(),"samples":total,"full_clearance":fit,"wheel_support":wheels,"wheel_tests":3*total,"within":settled,"contact_material":material_match,"max_height_error":max_y,"max_slope_deg":rad_to_deg(steep),"max_pages":peaks,"blockers":blockers,"unsupported":unsupported,"first_failures":samples}))
 game.return_to_menu();await ticks(8);quit(1 if failures else 0)
