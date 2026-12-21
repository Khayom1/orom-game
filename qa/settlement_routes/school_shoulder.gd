extends "res://qa/drainage/field_gate.gd"
## School-side shoulder; geometric check only. Yielding behavior requires a separate traffic test; no real crosswalk claim.
const TRIP=[[-183.55,347.56],[-184.89,350.80],[-201.63,343.86],[-207.87,341.28],[-208.51,341.04],[-216.74,339.96],[-219.10,340.33],[-243.92,343.36],[-253.90,347.86],[-256.0,348.78]]
func run()->void:
 await mount_solo()
 var ok:bool=is_instance_valid(game) and is_instance_valid(game.session) and game.mount_stage=="ready" and game.session.lan_role.is_empty()
 if not check(ok,"Solo"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var rays:=0;var ground:=0;var hits:=[];var stops:=[]
 var ss:=world.get_world_3d().direct_space_state
 var cap:=CapsuleShape3D.new();cap.height=1.35;cap.radius=.30
 for s in range(1,TRIP.size()):
  var a:=v2(TRIP[s-1]);var b:=v2(TRIP[s]);var span:=a.distance_to(b);var n:=ceili(span/.35);var no:=a.direction_to(b).orthogonal()
  var mid:=a.lerp(b,.5);world.set_visit_focus(Vector3(mid.x,world.visit_floor_at(mid.x,mid.y),mid.y));await ticks(2)
  for j in range(n+1):
   for band:float in [-.25,0.,.25]:
    var c:=a.lerp(b,float(j)/n)+no*band;var y:=floor_y(c);var v:=Vector3(c.x,y,c.y)
    var ray:=PhysicsRayQueryParameters3D.create(v+Vector3.UP*.65,v-Vector3.UP*.65,1,[actor.get_rid()]);var hit:=ss.intersect_ray(ray);rays+=1
    if not hit.is_empty() and hit.normal.y>.80:ground+=1
    var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.transform=Transform3D(Basis.IDENTITY,v+Vector3.UP*.94);q.collision_mask=1;q.exclude=[actor.get_rid()]
    for h in ss.intersect_shape(q,3):
     var id:=str(h.collider.name)
     if hits.size()<12 and not id in hits:hits.append(id);stops.append([s,c.x,c.y])
 var results:=[]
 for twice in 2:
  var path:=TRIP.duplicate()
  if twice:path.reverse()
  var tr:Dictionary=await walk(path);results.append(tr)
  check(tr.end>tr.length-.46 and tr.ticks==tr.grounded and tr.worst_step<.2 and tr.lateral<.85,"real visitor both ways")
 check(rays==ground and hits.is_empty(),"all three bands continuously clear and grounded")
 print("SCHOOL_SHOULDER ",JSON.stringify({"rays":rays,"ground":ground,"obstacles":hits,"first_hit":stops,"walks":results,"path":TRIP,"checks":checks,"failed":failures}))
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)
