extends RefCounted
## Local-only virtual driver's seat view. This is not a player/actor seat or ownership system.
## Check real floor support and a finite outside-door capsule corridor, not cabin head clearance.
const CLEARANCE_RADIUS := .29
const STANDING_HEIGHT := 1.70
const MASK_ROAD := 1
const MASK_DOOR := 2|4
var _occupied: WeakRef

func _report(ok: bool,code: String,extra: Dictionary={}) -> Dictionary:
 var out := {"ok":ok,"code":code,"authority":"detached_camera_controls_only"}
 out.merge(extra)
 return out

func occupied() -> RigidBody3D:
 return _occupied.get_ref() as RigidBody3D if _occupied != null else null

func _standing(car: RigidBody3D,x: float,z: float) -> Dictionary:
 var state := car.get_world_3d().direct_space_state
 var pos := car.to_global(Vector3(x,0,z))
 var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.8,pos-Vector3.UP*2.2,MASK_ROAD,[car.get_rid()])
 var ground := state.intersect_ray(ray)
 if ground.is_empty() or ground.normal.y<.89:
  return {}
 return {"point":ground.position+Vector3.UP*(STANDING_HEIGHT*.5+.018),"ground_y":ground.position.y}

func _safe_area(car: RigidBody3D) -> Dictionary:
 if not is_instance_valid(car) or not car.is_inside_tree() or not car.has_method("seat_marker_local"):
  return _report(false,"UNKNOWN_OR_NOT_MOUNTED")
 var v: Dictionary=car.observed()
 if v.contact_count<3 or car.linear_velocity.length()>.24 or car.angular_velocity.length()>.12 or car.global_transform.basis.y.dot(Vector3.UP)<.96:
  return _report(false,"NOT_GROUNDED_STATIONARY")
 var w: float = car.get_vehicle_spec().dims.x
 var seat: Vector3=car.seat_marker_local()
 if not seat.is_finite() or seat.x>=0.0 or absf(seat.x)>=w/2:
  return _report(false,"NO_ADMISSIBLE_ART_SEAT")
 var approach:=_standing(car,-w*.5-1.18,seat.z)
 var exterior:=_standing(car,-w*.5-.51,seat.z)
 if approach.is_empty() or exterior.is_empty() or absf(float(approach.ground_y)-float(exterior.ground_y))>.09:
  return _report(false,"OUTSIDE_DOOR_SUPPORT")
 var capsule:=CapsuleShape3D.new()
 capsule.height=STANDING_HEIGHT
 capsule.radius=CLEARANCE_RADIUS
 var state:=car.get_world_3d().direct_space_state
 var q:=PhysicsShapeQueryParameters3D.new()
 q.shape=capsule
 q.collision_mask=MASK_DOOR
 q.transform=Transform3D(Basis.IDENTITY,approach.point)
 if not state.intersect_shape(q,1).is_empty():
  return _report(false,"DOOR_APPROACH_OCCUPIED")
 q.motion=exterior.point-approach.point
 var sweep:=state.cast_motion(q)
 if sweep.size()!=2 or sweep[0]<.998:
  return _report(false,"DOOR_CORRIDOR_OBSTRUCTED")
 q.transform=Transform3D(Basis.IDENTITY,exterior.point)
 q.motion=Vector3.ZERO
 if not state.intersect_shape(q,1).is_empty():
  return _report(false,"DOOR_ENDPOINT_OCCUPIED")
 var approach_pos: Vector3=approach.point
 return _report(true,"DETACHED_DOOR_CLEAR",{"ground_y":exterior.ground_y,"corridor_m":q.transform.origin.distance_to(approach_pos),"seat_marker_local_m":[seat.x,seat.y,seat.z]})

func enter(car: RigidBody3D) -> Dictionary:
 if occupied()!=null:
  return _report(false,"LOCAL_VIRTUAL_SEAT_ALREADY_HELD")
 var clearance:=_safe_area(car)
 if clearance.ok:
  _occupied=weakref(car)
 return clearance

func exit(car: RigidBody3D) -> Dictionary:
 if occupied()==null or occupied()!=car:
  return _report(false,"LOCAL_VIRTUAL_SEAT_NOT_HELD")
 var clearance:=_safe_area(car)
 if clearance.ok:
  _occupied=null
 return clearance
