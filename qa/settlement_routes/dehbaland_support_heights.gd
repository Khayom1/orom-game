extends "res://qa/yozgand_world_physics_stress.gd"
const TRIP=[[-183.55,347.56],[-184.89,350.8],[-201.63,343.86],[-207.87,341.28],[-208.51,341.04],[-216.74,339.96],[-219.1,340.33],[-243.92,343.36],[-253.9,347.86],[-256.0,348.78],[-321.88,378.0],[-390.26,408.49],[-395.12,411.25],[-398.38,412.72],[-401.4,414.06],[-406.9,415.86],[-428.95,425.68],[-430.24,426.17],[-430.16,431.28],[-429.51,433.4],[-406.0,490.86],[-381.15,551.4],[-379.49,554.03],[-363.29,547.56],[-296.4,520.86],[-232.69,495.4],[-203.72,483.57]]
func vec(v:Array)->Vector2:return Vector2(v[0],v[1])
func run()->void:
 if not await mount_solo():quit(1);return
 var ss:=world.get_world_3d().direct_space_state;var low:=INF;var high:=-INF;var low_at:=Vector2.ZERO;var high_at:=Vector2.ZERO;var checks:=0;var misses:=0;var stop:=[];var segments:=[];var min_normal:=1.;var greatest_delta:=0.
 for i in range(TRIP.size()-1):
  var a:=vec(TRIP[i]);var b:=vec(TRIP[i+1]);var n:=maxi(1,ceili(a.distance_to(b)/.50));var lo:=INF;var hi:=-INF
  for j in range(n+1):
   var p:=a.lerp(b,float(j)/n);var y:float=world.visit_floor_at(p.x,p.y);var foot:=Vector3(p.x,y,p.y)
   if j%34==0:place(foot+Vector3.UP*.13);await ticks(7)
   var ray:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.68,foot-Vector3.UP*.68,1,[actor.get_rid()]);var h:=ss.intersect_ray(ray);checks+=1
   if h.is_empty():misses+=1;continue
   var level:float=h.position.y;lo=minf(lo,level);hi=maxf(hi,level);min_normal=minf(min_normal,h.normal.y);greatest_delta=maxf(greatest_delta,absf(level-y))
   if level<low:low=level;low_at=p
   if level>high:high=level;high_at=p
   if j==0 or (i==TRIP.size()-2 and j==n):stop.append([p.x,p.y,level,y])
  segments.append([i,lo,hi])
 print("DEH_GROUNDED_HEIGHTS ",JSON.stringify({"stock_source":"37d9b1f","samples":checks,"misses":misses,"min_y":low,"min_xz":[low_at.x,low_at.y],"max_y":high,"max_xz":[high_at.x,high_at.y],"datum_egm2008":355.02,"min_up_normal":min_normal,"max_floor_query_difference_m":greatest_delta,"points_xzy_and_floor":stop,"segments":segments}))
 game.return_to_menu();await ticks(14);quit(1 if misses else 0)
