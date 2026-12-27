extends "school_taxi_rider.gd"
const BusCabin=preload("school_minibus_cabin.gd")
func seat_on(car:RefCounted)->void:
 if not BusCabin.allowed(p,slot) or not is_instance_valid(car) or not is_instance_valid(car.body) or d.player.global_position.distance_squared_to(car.body.global_position)>20.*20. or not car.skin.near_model:
  unseat();return
 if is_instance_valid(seat):return
 var src:PackedScene=d.pool.get_scene(p.art,false)
 if src!=null:seat=BusCabin.mount(car.body,p,src,slot)

func step(dt:float,eye:Vector3)->void:
 # The game calendar runs 60× real time. Far walking is a cursor along the
 # actual path; base rider motion has 5× coarse progress. Apply the extra
 # factor only beyond the resident display/physics bubble and never cross
 # its warm boundary in one update. Visible child speed/animation unchanged.
 eye=observer(eye)
 var gap:=Vector2(eye.x-position.x,eye.z-position.z).length()
 if gap>128. and not _cam_watches(position):
  super.step(minf(dt*12.,maxf(dt,(gap-125.)/6.25)),eye)
 else:
  super.step(dt,eye)
