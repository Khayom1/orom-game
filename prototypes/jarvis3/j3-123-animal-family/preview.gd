extends Node3D
const Visual := preload("res://animal_visual.gd")
const CLIPS := ["idle","walk","feed","drink"]
var items: Array[Node3D] = []
var started := 0
var toggled := 0
var display_lod := 0
var label: Label

func _ready() -> void:
 var material := Visual.make_material()
 for i in 2:
  var animal := Visual.new()
  if not animal.configure("cattle" if i==0 else "goat",material):
   get_tree().quit(3)
   return
  animal.position=Vector3(-.78 if i==0 else .78,0,0)
  animal.rotation.y=deg_to_rad(-18 if i==0 else 22)
  add_child(animal)
  items.append(animal)
 var plinth := MeshInstance3D.new()
 var pad := BoxMesh.new()
 pad.size=Vector3(4.8,.055,3.35)
 var green := StandardMaterial3D.new()
 green.albedo_color=Color("#788467")
 pad.material=green
 plinth.mesh=pad
 plinth.position.y=-.0275
 add_child(plinth)
 var world := WorldEnvironment.new()
 var env := Environment.new()
 env.background_mode=Environment.BG_COLOR
 env.background_color=Color("#2f4752")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("#f6e8dc")
 env.ambient_light_energy=.63
 world.environment=env
 add_child(world)
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees=Vector3(-57,-27,0)
 sun.light_energy=.88
 sun.shadow_enabled=false
 add_child(sun)
 var camera := Camera3D.new()
 add_child(camera)
 camera.position=Vector3(3.0,2.2,-5.4)
 camera.look_at(Vector3(0,.50,-.04))
 camera.projection=Camera3D.PROJECTION_ORTHOGONAL
 camera.size=3.0
 camera.current=true
 var overlay := CanvasLayer.new()
 add_child(overlay)
 label=Label.new()
 label.position=Vector2(22,20)
 label.add_theme_color_override("font_color",Color("#f4e4c7"))
 overlay.add_child(label)
 started=Time.get_ticks_usec()
 _label()

func _label() -> void:
 label.text="OROM / CATTLE & GOAT / %s · LOD%d\nSpace: next pose    L: change geometry tier" % [CLIPS[toggled].to_upper(),display_lod]

func _process(_dt: float) -> void:
 for i in items.size():
  items[i].pose(CLIPS[toggled],Time.get_ticks_usec()-started+i*135000)

func _unhandled_key_input(event: InputEvent) -> void:
 if not event is InputEventKey or not event.pressed or event.echo:
  return
 if event.keycode==KEY_SPACE:
  toggled=(toggled+1)%CLIPS.size()
  started=Time.get_ticks_usec()
 elif event.keycode==KEY_L:
  display_lod=1-display_lod
  for item in items:
   item.set_visual_lod(display_lod)
 _label()
