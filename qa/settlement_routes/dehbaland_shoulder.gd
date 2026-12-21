extends "res://qa/drainage/field_gate.gd"
## School and two road shoulders; movement gate only. No claimed signal or real crosswalk.
const TRIP=[[-183.55,347.56],[-184.89,350.8],[-201.63,343.86],[-207.87,341.28],[-208.51,341.04],[-216.74,339.96],[-219.1,340.33],[-243.92,343.36],[-253.9,347.86],[-256.0,348.78],[-321.88,378.0],[-390.26,408.49],[-395.12,411.25],[-398.38,412.72],[-401.40,414.06],[-406.9,415.86],[-428.95,425.68],[-430.24,426.17],[-430.16,431.28],[-429.51,433.4],[-406.0,490.86],[-381.15,551.4],[-379.49,554.03],[-363.29,547.56],[-296.4,520.86],[-232.69,495.4],[-203.72,483.57]]
func trace_walk(route:Array)->Dictionary:
 var curve:=Curve3D.new()
 for p in route:curve.add_point(Vector3(p[0],0,p[1]))
 curve.bake_interval=.42
 var at:=curve.get_point_position(0)
 at.y=world.visit_floor_at(at.x,at.z)+.10
 place(at);await ticks(22)
 var hud=game.session.visit_controls;var length:=curve.get_baked_length()
 var spikes:=[]; var worst_y:=0.;var location:=Vector3.ZERO
 var grounded:=0;var frames:=0;var station:=0.;var lateral:=0.;var maxstep:=0.;var prev:=actor.global_position
 for i in range(ceili(length*48.)+100):
  var current:=actor.global_position;var flat:=Vector3(current.x,0,current.z)
  station=curve.get_closest_offset(flat)
  var step:=current.distance_to(prev)
  if step>maxstep:maxstep=step;location=current;worst_y=current.y-prev.y
  if step>.149 and spikes.size()<20:
   var names:=[]
   for c in actor.get_slide_collision_count():names.append(str(actor.get_slide_collision(c).get_collider().name))
   spikes.append([station,[prev.x,prev.y,prev.z],[current.x,current.y,current.z],step,names])
  prev=current
  lateral=maxf(lateral,flat.distance_to(curve.sample_baked(station)))
  grounded+=int(actor.is_on_floor());frames+=1
  if station>=length-.40:break
  var aim:=curve.sample_baked(minf(length,station+.9))-flat
  actor.yaw=atan2(-aim.x,-aim.z);hud.move_vector=Vector2.UP
  await physics_frame
 hud.move_vector=Vector2.ZERO
 return {"length":length,"end":station,"ticks":frames,"grounded":grounded,"worst_xyz":[location.x,location.y,location.z],"spikes":spikes,"worst_y":worst_y,"worst_step":maxstep,"lateral":lateral}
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
  
  for j in range(n+1):
   if j%45==0:
    var at:=a.lerp(b,float(j)/n);place(Vector3(at.x,floor_y(at)+.10,at.y));await ticks(8)
   for band:float in [-.25,0.,.25]:
    var c:=a.lerp(b,float(j)/n)+no*band;var y:=floor_y(c);var v:=Vector3(c.x,y,c.y)
    var ray:=PhysicsRayQueryParameters3D.create(v+Vector3.UP*.65,v-Vector3.UP*.65,1,[actor.get_rid()]);var hit:=ss.intersect_ray(ray);rays+=1
    if not hit.is_empty() and hit.normal.y>.80:ground+=1
    var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.transform=Transform3D(Basis.IDENTITY,v+Vector3.UP*.94);q.collision_mask=1;q.exclude=[actor.get_rid()]
    for h in ss.intersect_shape(q,3):
     var id:=str(h.collider.name)
     if hits.size()<12 and not id in hits:hits.append(id);stops.append([s,c.x,c.y])
 print("DEHB_APPROACH_SUPPORT ",JSON.stringify({"ground":ground,"rays":rays,"stops":stops,"obstacles":hits}))
 var results:=[]
 for twice in 2:
  var path:=TRIP.duplicate()
  if twice:path.reverse()
  print("DEHB_WALK_BEGIN ",twice);var tr:Dictionary=await trace_walk(path);results.append(tr);print("DEHB_WALK ",JSON.stringify(tr))
  check(tr.end>tr.length-.46 and tr.ticks==tr.grounded and tr.worst_step<.2 and tr.lateral<.85,"real visitor both ways")
 check(rays==ground and hits.is_empty(),"all three bands continuously clear and grounded")
 print("DEHB_ROUTE ",JSON.stringify({"rays":rays,"ground":ground,"obstacles":hits,"first_hit":stops,"walks":results,"path":TRIP,"checks":checks,"failed":failures}))
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)
