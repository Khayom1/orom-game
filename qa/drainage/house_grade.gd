extends "res://qa/yozgand_world_physics_stress.gd"
## Native joined-apron/threshold survey, separate from unsurveyed real house heights.
const SITES=preload("res://world/yozgand/family_sites.json")
func vec(p:Array)->Vector2:return Vector2(p[0],p[1])
func run()->void:
 await mount_solo()
 var ok:bool=is_instance_valid(game) and is_instance_valid(game.session) and game.mount_stage=="ready" and game.session.lan_role.is_empty()
 if not check(ok,"stock Solo active"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var family:Node3D=world.get_node("TwentyEnterableFamilyHomes")
 var direct:=world.get_world_3d().direct_space_state
 var points:=0;var supported:=0;var worst_grade:=0.;var worst_offset:=0.;var largest_grade_home:=0;var max_grade_change:=0.;var rows:=[]
 for row:Dictionary in SITES.data.placements:
  var address:=int(row.address)
  var gg:Vector3=family.gates[address];var a:=vec(row.road_join_xz);var b:=Vector2(gg.x,gg.z)
  var tangent:=a.direction_to(b);var normal:=Vector2(-tangent.y,tangent.x)
  var n:=maxi(3,ceili(a.distance_to(b)/.28));var mx:=0.;var off:=0.;var total:=0.
  world.set_visit_focus(gg);await ticks(3)
  for band:float in [-.4,0.,.4]:
   var prev:=0.
   for j in range(n+1):
    var at:=a.lerp(b,float(j)/n)+normal*band
    var y:float=world.terrain.height_local(at.x,at.y)
    var raw:float=world.terrain.ungraded_height_local(at.x,at.y)
    max_grade_change=maxf(max_grade_change,absf(y-raw))
    var above:=Vector3(at.x,maxf(y,gg.y)+.34,at.y)
    var hit:=direct.intersect_ray(PhysicsRayQueryParameters3D.create(above,above-Vector3.UP*1.3,1,[actor.get_rid()]))
    points+=1
    if hit.is_empty() or hit.normal.y<=.61:continue
    supported+=1
    var surface:float=hit.position.y
    if j>0:mx=maxf(mx,absf(surface-prev)*n/a.distance_to(b))
    if j==n:off=maxf(off,absf(surface-gg.y))
    prev=surface;total+=1
  rows.append([address,n,roundf(mx*1000.)*.1,off,total])
  if mx>worst_grade:largest_grade_home=address
  worst_grade=maxf(worst_grade,mx);worst_offset=maxf(worst_offset,off)
 check(rows.size()==20 and points==supported,"all 20 authored approaches continuously supported across left, centre, right")
 print("HOUSE_GRADE ",JSON.stringify({"houses":rows,"rays":points,"supported":supported,"max_segment_grade":worst_grade,"worst_address":largest_grade_home,"largest_gate_delta":worst_offset,"local_grading_vs_dsm_max":max_grade_change}))
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)
