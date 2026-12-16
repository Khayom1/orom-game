extends Node3D
const Yard:=preload("res://yard_visual.gd")
var actors:Array[Node3D]=[]
var play:=0
var tier:=0
var clock:=0
var text:Label
const HORSE:=["idle","walk","feed"]
const CHICKEN:=["idle","walk","peck"]
func _ready()->void:
 var m:=Yard.palette_material()
 for i in 2:
  var a:=Yard.new()
  if not a.configure("horse" if i==0 else "chicken",m):
   get_tree().quit(3)
   return
  a.position=Vector3(-.74,0,0) if i==0 else Vector3(1.15,0,-.47)
  a.rotation.y=deg_to_rad(-12. if i==0 else -29.)
  add_child(a)
  actors.append(a)
 var ground:=MeshInstance3D.new()
 var slab:=BoxMesh.new()
 slab.size=Vector3(5.5,.05,3.85)
 var ochre:=StandardMaterial3D.new()
 ochre.albedo_color=Color("#9b896a")
 slab.material=ochre
 ground.mesh=slab
 ground.position.y=-.025
 add_child(ground)
 var env:=Environment.new()
 env.background_mode=Environment.BG_COLOR
 env.background_color=Color("#3b4645")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("#fff1e2")
 env.ambient_light_energy=.64
 var e:=WorldEnvironment.new()
 e.environment=env
 add_child(e)
 var sun:=DirectionalLight3D.new()
 sun.rotation_degrees=Vector3(-51,18,0)
 sun.light_energy=.82
 sun.shadow_enabled=false
 add_child(sun)
 var camera:=Camera3D.new()
 add_child(camera)
 camera.position=Vector3(3.5,2.75,-6.4)
 camera.look_at(Vector3(.0,.70,-.13))
 camera.projection=Camera3D.PROJECTION_ORTHOGONAL
 camera.size=3.2
 camera.current=true
 var layer:=CanvasLayer.new()
 text=Label.new()
 text.position=Vector2(18,18)
 text.add_theme_color_override("font_color",Color("#fff3d1"))
 add_child(layer)
 layer.add_child(text)
 clock=Time.get_ticks_usec()
 _label()
func _process(_dt:float)->void:
 if actors.size()!=2:
  return
 var us:=Time.get_ticks_usec()-clock
 actors[0].pose(HORSE[play],us)
 actors[1].pose(CHICKEN[play],us+128000)
func _label()->void:
 text.text=("OROM / YARD STUDIES / %s · %s / LOD%d\nSpace: next motion    L: geometry tier"%
  [HORSE[play].to_upper(),CHICKEN[play].to_upper(),tier])
func _unhandled_key_input(e:InputEvent)->void:
 if not e is InputEventKey or not e.pressed or e.echo:
  return
 if e.keycode==KEY_SPACE:
  play=(play+1)%3
  clock=Time.get_ticks_usec()
 elif e.keycode==KEY_L:
  tier=1-tier
  for a in actors:
   a.set_visual_lod(tier)
 _label()
