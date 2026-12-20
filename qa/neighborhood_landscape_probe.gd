extends "res://qa/yozgand_world_physics_stress.gd"
## Actual Solo mount: separately test loaded near/far render batches, trunk
## contacts and native ground at a bounded stratified sample of planted cells.
const D=preload("res://game/yozgand/district-landscape.json")
func run()->void:
 if not check(await mount_solo(),"stock title -> Solo"):quit(1);return
 var landscape:Node3D=world.settlement_plants
 var bank:Node3D=world.get_node("OrchardsCourtyardsAndTreeLines")
 var timber:Node3D=world.solid_landscape
 var idx=world.get_world_3d().direct_space_state
 var hits:=0;var ground_ok:=0;var total:=0;var leaks:=0;var badmesh:=0;var nodes:=0;var ground_delta:=0.
 var issue:Array=[];var kinds:Dictionary={};var maxgroups:=0;var mins:=2147483647;var bounded:=0
 if not check(is_instance_valid(timber) and landscape.count==667,"typed 482 western and 185 town trees; native local timber established"):quit(1);return
 for reg:Dictionary in D.data.regions:
  var count:=reg.records.size() as int;var each:=maxi(1,count/20)
  var indices:Array=range(0,count,each)
  var species:Dictionary={}
  for ix in count:
   var kind:=int(reg.records[ix][2])
   if not species.has(kind):
    species[kind]=true
    if not indices.has(ix):indices.append(ix)
  for ix:int in indices:
   var row:Array=reg.records[ix];var pos:=Vector2(row[0],row[1]);var key:Vector2i=landscape._cell(pos);var k:=int(row[2])
   var y:float=world.height_local(pos.x,pos.y) if reg.name=="west" else world.corridor.base_height(pos)
   var at:=Vector3(pos.x,y,pos.y)
   var stand:=at+Vector3(1.6,.2,1.6);stand.y=world.visit_floor_at(stand.x,stand.z)+.15;place(stand);world.set_visit_focus(stand)
   for i in 400:
    if not landscape.is_processing() and landscape.groups.has(key):break
    await process_frame
   await ticks(4);total+=1;maxgroups=maxi(maxgroups,landscape.groups.size());mins=mini(mins,landscape.groups.size())
   if landscape.groups.size()<landscape.all.size():bounded+=1
   for other:Vector2i in landscape.groups:
    if landscape.region_names[other]!=reg.name:leaks+=1
   if not landscape.groups.has(key):issue.append(["not loaded",key]);continue
   var group:Node3D=landscape.groups[key]
   var shape:Node3D=group.get_node_or_null("%s_%d_%d_near"%[landscape.SPECIES[k],key.x,key.y])
   if shape==null or shape.multimesh.mesh!=bank._near[k]:badmesh+=1;continue
   nodes+=group.get_child_count()
   var f:=Vector3(at.x,at.y+1.,at.z)
   var ray=idx.intersect_ray(PhysicsRayQueryParameters3D.create(f+Vector3.RIGHT*1.1,f-Vector3.RIGHT*1.1,1))
   if ray and is_instance_valid(ray.collider) and ray.collider.get_meta("impact_material",&"")==&"wood":hits+=1
   else:issue.append(["trunk absent",reg.name,ix,str(ray.get("collider",""))])
   var near:=at+Vector3(1.6,0.,0.);var yy:float=world.visit_floor_at(near.x,near.z)
   var floor_hit=idx.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(near.x,yy+1.1,near.z),Vector3(near.x,yy-1.1,near.z),1))
   if floor_hit:
    var delta:=absf(yy-floor_hit.position.y);ground_delta=maxf(ground_delta,delta)
    if delta<.2 and floor_hit.normal.y>.75:ground_ok+=1
   kinds[k]=true
 # Retreat far into the existing center of the 7.2 km inter-settlement route.
 var middle:Vector3=world.corridor.point_at(3150.);place(middle+Vector3.UP*.16);world.set_visit_focus(middle);await ticks(8)
 check(landscape.groups.size()==0 and not landscape.is_processing(),"assets from both settlements released in the middle of the live route")
 check(hits==total and ground_ok==total,"trunks are tangible and firmly placed on native ground")
 check(badmesh==0 and nodes>0 and leaks==0 and bounded==total,"all tested native near meshes reused, no distant neighborhood loaded")
 print("LANDSCAPE_PROBE ",JSON.stringify({"total":total,"trunk":hits,"ground":ground_ok,"height_error":ground_delta,"mesh_misses":badmesh,"min_groups":mins,"peak_groups":maxgroups,"source_groups":landscape.all.size(),"other_area_groups":leaks,"modes":kinds.keys(),"issues":issue.slice(0,15)}))
 game.return_to_menu();await ticks(10);quit(1 if failures else 0)
