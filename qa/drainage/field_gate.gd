extends "res://qa/yozgand_world_physics_stress.gd"
## Stock Solo (not isolated terrain), one initial pose per test walk, then controls only.
const Layout = preload("res://assets/yozgand_real/field_swale.gd")
var samples:=0
var support:=0
var worst_floor_difference:=0.
var worst_rise:=0.
func v2(p:Array)->Vector2:return Vector2(p[0],p[1])
func floor_y(p:Vector2)->float:return world.visit_floor_at(p.x,p.y)
func survey(run:Array)->Dictionary:
 var metres:=0.;var worst:=0.;var previous:=floor_y(v2(run[0]));var count:=0
 var direct:=world.get_world_3d().direct_space_state
 for i in range(1,run.size()):
  var a:=v2(run[i-1]);var b:=v2(run[i]);var span:=a.distance_to(b);metres+=span
  var n:=ceili(span/.78)
  for j in range(1,n+1):
   var p:=a.lerp(b,float(j)/n);var y:=floor_y(p)
   var origin:=Vector3(p.x,y+1.6,p.y);var q:=PhysicsRayQueryParameters3D.create(origin,origin-Vector3.UP*3.0,1,[actor.get_rid()])
   var hit:=direct.intersect_ray(q);samples+=1;count+=1
   if not hit.is_empty():
    var error:=absf(y-hit.position.y);worst_floor_difference=maxf(worst_floor_difference,error)
    if error<.045 and hit.normal.y>.95:support+=1
   worst=maxf(worst,y-previous);previous=y
 worst_rise=maxf(worst_rise,worst)
 return {"length":metres,"fall":floor_y(v2(run[0]))-previous,"rise":worst,"samples":count}
func walk(route:Array)->Dictionary:
 var curve:=Curve3D.new()
 for p in route:curve.add_point(Vector3(p[0],0,p[1]))
 curve.bake_interval=.42
 var at:=curve.get_point_position(0)
 at.y=world.visit_floor_at(at.x,at.z)+.10
 place(at);await ticks(22)
 var hud=game.session.visit_controls;var length:=curve.get_baked_length()
 var grounded:=0;var frames:=0;var station:=0.;var lateral:=0.;var maxstep:=0.;var prev:=actor.global_position
 for i in range(ceili(length*48.)+100):
  var current:=actor.global_position;var flat:=Vector3(current.x,0,current.z)
  station=curve.get_closest_offset(flat)
  maxstep=maxf(maxstep,current.distance_to(prev));prev=current
  lateral=maxf(lateral,flat.distance_to(curve.sample_baked(station)))
  grounded+=int(actor.is_on_floor());frames+=1
  if station>=length-.40:break
  var aim:=curve.sample_baked(minf(length,station+.9))-flat
  actor.yaw=atan2(-aim.x,-aim.z);hud.move_vector=Vector2.UP
  await physics_frame
 hud.move_vector=Vector2.ZERO
 return {"length":length,"end":station,"ticks":frames,"grounded":grounded,"worst_step":maxstep,"lateral":lateral}
func run()->void:
 # The reusable mount helper also inspects unrelated streamed route signs;
 # that probe is absent in some older Solo packages. Validate just our gate.
 await mount_solo()
 var ok:bool=is_instance_valid(game) and is_instance_valid(game.session) and game.mount_stage=="ready" and game.session.lan_role.is_empty()
 if not check(ok,"actual Solo title and touch control"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 if not check(is_instance_valid(world) and is_instance_valid(actor),"native avatar and world"):quit(1);return
 var baseline:bool="--baseline" in OS.get_cmdline_user_args()
 var street:Node3D=world.get_node("RoadsFieldsAndRills");var report:Dictionary=street.stats
 var art:Mesh=street.get_node("RoadFieldSurface").mesh
 check(report.surfaces==1 and art.get_surface_count()==1,"original single road and field surface remains")
 if baseline:check(float(report.ravine_m)>700,"baseline paints long study-edge ravine")
 else:check(float(report.ravine_m)==0 and float(report.field_swale_m)>130.,"replaces unfounded continuous map-edge water with two seasonal feeders and collector")
 var details:=[]
 for run_data:Array in Layout.LINES:
  var part:=survey(run_data);details.append(part)
  check(part.fall>.02,"each reach ends below its start")
 check(worst_rise<.00025 and samples==support,"actual play floor permits downstream gradient; all rays grounded")
 check(Layout.WEST[-1]==Layout.EAST[-1] and Layout.WEST[-1]==Layout.COLLECTOR[0],"two reaches share one concrete junction")
 var travels:=[]
 for side:Array in [Layout.WEST,Layout.EAST]:
  var path:=side.duplicate();path.append_array(Layout.COLLECTOR.slice(1))
  for twice in 2:
   if twice:path.reverse()
   var tr:Dictionary=await walk(path);travels.append(tr)
   check(tr.end>=tr.length-.45 and tr.grounded==tr.ticks and tr.worst_step<.20 and tr.lateral<.85,"continuous actual footsteps on ground in both directions")
 print("FIELD_SWale_NATIVE ",JSON.stringify({"baseline":baseline,"legacy_m":report.ravine_m,"field_m":report.get("field_swale_m",0),"reaches":details,"ground":support,"samples":samples,"worst_floor_delta":worst_floor_difference,"walks":travels,"checks":checks,"failed":failures}))
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)
