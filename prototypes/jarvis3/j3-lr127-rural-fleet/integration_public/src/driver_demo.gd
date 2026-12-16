extends Node3D
## Local preview and keyboard driving. Never reads/writes actual saves.
const Adapter:=preload("stage_adapter.gd")
const SeatGate:=preload("seat_gate.gd")
var adapter:=Adapter.new()
var seat:=SeatGate.new()
var rows: Array=[]
var cars: Array[RigidBody3D]=[]
var camera: Camera3D
var hud: Label
var index:=0
var wet:=false
var interact:=false
var cycle:=false
var rain_edge:=false
var reason:="Loading eight authored vehicle assets…"
var ready_drive:=false

func _ready() -> void:
 var d: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/detached_registry.json"))
 if not d is Dictionary:
  return
 rows=d.instances
 var sun:=DirectionalLight3D.new()
 sun.rotation_degrees=Vector3(-56,-22,0)
 sun.light_energy=1.25
 add_child(sun)
 var env:=WorldEnvironment.new()
 env.environment=Environment.new()
 env.environment.background_mode=Environment.BG_COLOR
 env.environment.background_color=Color("#aec4d1")
 env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.environment.ambient_light_color=Color("#ccdce5")
 env.environment.ambient_light_energy=.70
 add_child(env)
 var floor:=StaticBody3D.new()
 floor.position=Vector3(0,-.35,0)
 floor.collision_layer=1
 floor.collision_mask=2
 floor.set_meta("road_surface","dry_asphalt")
 var box:=CollisionShape3D.new()
 var shape:=BoxShape3D.new()
 shape.size=Vector3(560,.70,560)
 box.shape=shape
 floor.add_child(box)
 var slab:=MeshInstance3D.new()
 var ground:=BoxMesh.new()
 ground.size=shape.size
 var concrete:=StandardMaterial3D.new()
 concrete.albedo_color=Color("#7c8582")
 ground.material=concrete
 slab.mesh=ground
 floor.add_child(slab)
 add_child(floor)
 for i in range(-6,7):
  if not i==0:
   _paint_line(Vector3(i*12.0+.0,.006,16.0),Vector3(.07,.012,92.0))
 for i in range(-4,5):
  if not i==0:
   _paint_line(Vector3(15.0,.006,i*14.0),Vector3(.07,.012,62.0),PI*.5)
 var layer:=CanvasLayer.new()
 add_child(layer)
 hud=Label.new()
 hud.position=Vector2(22,20)
 hud.add_theme_font_size_override("font_size",18)
 hud.add_theme_color_override("font_shadow_color",Color("#1c2323"))
 hud.add_theme_constant_override("shadow_offset_x",2)
 hud.add_theme_constant_override("shadow_offset_y",2)
 layer.add_child(hud)
 camera=Camera3D.new()
 add_child(camera)
 camera.position=Vector3(0,13,18)
 camera.look_at(Vector3(0,.35,0))
 hud.text=reason
 await get_tree().process_frame
 if not adapter.prewarm():
  reason="HOLD: an exact model visual could not be prewarmed."
  hud.text=reason
  return
 for i in rows.size():
  if i%2==0:
   await get_tree().physics_frame
  var car:=adapter.spawn(rows[i])
  if car==null:
   reason="HOLD: exact fixture could not mount "+rows[i].instance_id
   hud.text=reason
   return
  var at: Array=rows[i].position_xz_m
  car.position=Vector3(float(at[0]),adapter.spawn_height(car),float(at[1]))
  car.rotation.y=float(rows[i].yaw_rad)
  add_child(car)
  cars.append(car)
 reason="Select a parked car, then E."
 ready_drive=true

func _paint_line(at: Vector3,size: Vector3,rot: float=0.0) -> void:
 var n:=MeshInstance3D.new()
 n.position=at
 n.rotation.y=rot
 var b:=BoxMesh.new()
 b.size=size
 var m:=StandardMaterial3D.new()
 m.albedo_color=Color("#ceb981")
 b.material=m
 n.mesh=b
 add_child(n)

func _edge(value: bool,previous: bool) -> bool:
 return value and not previous

func _physics_process(_delta: float) -> void:
 if not ready_drive:
  return
 var choose:=Input.is_physical_key_pressed(KEY_TAB)
 if _edge(choose,cycle) and seat.occupied()==null:
  index=(index+1)%cars.size()
 cycle=choose
 var interact_now:=Input.is_physical_key_pressed(KEY_E)
 var target:=cars[index]
 if _edge(interact_now,interact):
  var decision: Dictionary
  if seat.occupied()==target:
   decision=seat.exit(target)
   if decision.ok:
    adapter.set_control(target,0,0,0,true,float(wet))
  else:
   decision=seat.enter(target)
  reason=decision.code
 interact=interact_now
 var rain_key:=Input.is_physical_key_pressed(KEY_R)
 if _edge(rain_key,rain_edge):
  wet=not wet
 rain_edge=rain_key
 if seat.occupied()==target:
  var throttle:=float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
  var steer:=float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
  var brake:=float(Input.is_physical_key_pressed(KEY_SPACE))
  adapter.set_control(target,throttle,brake,steer,false,1.0 if wet else 0.0)
 var o:=adapter.observe(target)
 var label: String = "DRIVING" if seat.occupied()==target else "SELECT"
 var surface: String = "wet" if wet else "dry"
 hud.text="OROM  ·  DETACHED VEHICLE LAB\n%s: %02d/%02d  %s · %s\n%s  |  %.1f km/h  |  %.0f RPM  |  gear %s  |  %.1f L  |  %s\nTab car  •  E virtual seat  •  W/S drive/reverse  •  A/D steer  •  Space brake  •  R rain\n%s"%[
  label,index+1,cars.size(),target.model_key,rows[index].fictional_plate,target.trim_id,
  float(o.forward_speed_m_s)*3.6,float(o.engine_rpm),o.gear,float(o.fuel_ml)/1000.0,surface,reason]

func _process(delta: float) -> void:
 if not ready_drive:
  return
 var target:=cars[index]
 var at:=target.global_position
 var driving:=seat.occupied()==target
 var offset:=Vector3(0,4.7,8.3) if driving else Vector3(-6,4.3,6.7)
 var wish:=at+target.global_transform.basis*offset
 camera.position=camera.position.lerp(wish,minf(delta*5.5,1.0))
 camera.look_at(at+Vector3.UP*.72)
 for c in cars:
  c.far_visual(c!=target and c.global_position.distance_squared_to(camera.position)>28.0*28.0)
