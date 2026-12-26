extends SceneTree
## Projection regression for the actual phone driving camera, not a new
## observer camera or a render/FPS claim. Test the imported moving wheel.
const Profile=preload("res://game/yozgand/porsche_911_gt3_rs.gd")
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
class InputStub extends Control:
 func consume_look()->Vector2:return Vector2.ZERO
class Visitor extends CharacterBody3D:
 var sensitivity:=1.
 var invert_y:=false
var checks:=0
var fails:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,detail:String)->void:
 checks+=1
 if not ok:fails+=1;printerr("PORSCHE_COCKPIT_FAIL ",detail)
func screen(camera:Camera3D,point:Vector3,aspect:float)->Vector2:
 var v:=camera.to_local(point)
 if v.z>=-camera.near:return Vector2.INF
 var h:=tan(deg_to_rad(camera.fov)*.5)
 return Vector2(.5+.5*v.x/(-v.z*h*aspect),.5-.5*v.y/(-v.z*h))
func run()->void:
 var f:=Fleet.new();root.add_child(f);f.set_physics_process(false);f.set_process(false)
 var car:=Vehicle.new()
 if not car.init_stage(Profile.ROW,Visual.new(),Store.new(true)):printerr("GT3 import failed");quit(2);return
 car.freeze=true;root.add_child(car);car.far_visual(false)
 var visual:Node3D=car.get_node("FleetVisual");f._register_cabin(car)
 f.actor=Visitor.new();f.add_child(f.actor);f.controls=InputStub.new();f.add_child(f.controls)
 f.camera=Camera3D.new();f.add_child(f.camera)
 f.current=car;f.aboard=true;f.seat_index=0;f._interior=true
 f._update_camera(0.)
 var cam:Camera3D=f.camera;var wheel:MeshInstance3D=car._art.porsche_steering
 var eye:=visual.to_local(cam.global_position)
 check(cam.get_parent()==car,"camera follows actual chassis")
 check(cam.keep_aspect==Camera3D.KEEP_HEIGHT,"projection assumption")
 check(eye.x<-.25 and eye.z-visual.to_local(wheel.global_position).z>.36,"eyes sit inside the driver's bucket, behind the native wheel")
 for aspect:float in [2340./1080.,16./9.]:
  var lower:=Vector2.ZERO;var upper:=Vector2.ONE;var count:=0
  for surface in wheel.mesh.get_surface_count():
   var vertices:PackedVector3Array=wheel.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
   for point in vertices:
    var p:=screen(cam,wheel.to_global(point),aspect)
    lower=lower.max(p);upper=upper.min(p);count+=1
  print("PORSCHE_COCKPIT_BOUNDS ",aspect," ",upper," ",lower," vertices=",count)
  check(count>1000 and upper.x>.08 and lower.x<.92 and upper.y>.38 and lower.y<.997,"whole original wheel is inside neutral viewport")
  check(lower.x-upper.x>.08 and lower.y-upper.y>.19,"wheel is large enough to read, not just one visible triangle")
  var road:=screen(cam,visual.to_global(Vector3(eye.x,0.,-15.)),aspect)
  check(road.y>.10 and road.y<.55,"road ahead stays visible above wheel")
 f.seat_index=1;f._update_camera(0.);check(visual.to_local(cam.global_position).x>.25,"passenger remains in opposite bucket")
 car.free();f.free();print("PORSCHE_COCKPIT ",checks-fails,"/",checks);quit(1 if fails else 0)
