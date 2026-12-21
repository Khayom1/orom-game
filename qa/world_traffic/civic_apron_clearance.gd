extends "res://qa/yozgand_world_physics_stress.gd"
## Measure scheduled centre lines vs the real ramp/landing footprints.
## A 2.5 m enclosing disk exceeds the 1.77 x 4.55 m car's horizontal half
## diagonal. Sample every .5 m and reserve another .5 m for intervening poses.
const Public:=preload("res://game/yozgand/panj_public_loop.gd")
var minima:Dictionary={}
var footprints:Dictionary={}
func observe(name:String,p:Vector3)->void:
 for kind:String in footprints:
  var site:Node3D=world.panj.art[kind]
  var v:Vector3=site.to_local(p)
  var rect:Rect2=footprints[kind];var q:=Vector2(v.x,v.z)
  var nearest:=q.clamp(rect.position,rect.end)
  var key:=kind+":"+name
  minima[key]=minf(float(minima.get(key,INF)),q.distance_to(nearest))
func run()->void:
 if not check(await mount_solo(),"real Solo mounts"):quit(1);return
 var reg:Node=world.find_child("RegionalRoadTraffic",true,false)
 var mgr:Node=world.find_child("LocalRoadTraffic",true,false)
 for i in 1250:
  if reg.route.ready and mgr.routes_ready():break
  await physics_frame
 var town:Node3D=world.panj
 place(town.global_position+Vector3.UP*.3)
 await ticks(90)
 footprints={"public_reception":Rect2(-1.90,3.10,3.80,7.92-3.10),"hospital":Rect2(-2.25,4.70,4.50,7.80-4.70)}
 if not check(town.art.has("public_reception") and town.art.has("hospital"),"authored reception and hospital sites are mounted"):quit(1);return
 var poses:=0
 for id:int in mgr.registry:
  var row:Dictionary=mgr.registry[id]
  if row.zone!="panj" or row.primary!=id:continue
  var t:RefCounted=row.track
  for i in range(ceili(t.limit_m*2.)+1):
   var xy:Vector2=t.flat(minf(i*.5,t.limit_m))
   observe("local",Vector3(xy.x,town.global_position.y,xy.y));poses+=1
 for tr:RefCounted in [reg.route.outbound,reg.route.inbound]:
  for i in range(ceili(tr.limit_m*2.)+1):
   observe("trunk",tr.point(minf(i*.5,tr.limit_m)));poses+=1
 var loop:=Public.build(town)
 for i in range(ceili(loop.get_baked_length()*2.)+1):
  observe("taxi_service",Public.pose(town,loop,loop.get_baked_length(),i*.5).origin);poses+=1
 var closest:=INF
 for d:float in minima.values():closest=minf(closest,d)
 print("CIVIC_APRON ",JSON.stringify({"center_to_apron":minima,"poses":poses,"smallest_conservative_body_clearance":closest-3.}))
 check(minima.size()==6 and closest>3.,"physical sedan envelope cannot overlap either ramp/landing on these routes")
 game.return_to_menu();await ticks(10);quit(int(failures>0))
