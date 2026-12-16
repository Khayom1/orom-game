extends Node3D
const Weather = preload("res://weather.gd")
const Presentation = preload("res://presentation.gd")
var w := Weather.new()
var view := Presentation.new()
var label: Label
var mode := -1
var paused := false

func _ready() -> void:
 add_child(w)
 add_child(view)
 if not view.setup(w):
  push_error(view.error)
  get_tree().quit(3)
  return
 var world := WorldEnvironment.new()
 var env := Environment.new()
 env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color = Color(0.87,0.94,0.84)
 env.ambient_light_energy = 0.66
 world.environment = env
 add_child(world)
 var key := DirectionalLight3D.new()
 key.rotation_degrees = Vector3(-51,-32,0)
 key.light_energy = 0.84
 key.shadow_enabled = false
 add_child(key)
 var camera := Camera3D.new()
 camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera.size = 7.1
 camera.position = Vector3(0.15,7.1,6.5)
 add_child(camera)
 camera.look_at(Vector3(0,0.36,0),Vector3.UP)
 camera.make_current()
 var ui := CanvasLayer.new()
 add_child(ui)
 var title := Label.new()
 title.text = "OROM  /  RAIN AND WIND CUES"
 title.position = Vector2(26,20)
 title.add_theme_font_size_override("font_size",23)
 ui.add_child(title)
 label = Label.new()
 label.position = Vector2(27,51)
 ui.add_child(label)
 var help := Label.new()
 help.position = Vector2(27,616)
 help.text = "0 effects off   |   1 dry wind   |   2 rain only   |   3 combined   |   Space pause   |   R replay"
 ui.add_child(help)

func _physics_process(_delta: float) -> void:
 if label == null or paused:
  return
 var frame := w.tick%660
 if mode == 0:
  w.apply(0,0,false)
 elif mode == 1:
  w.apply(0,8700,true)
 elif mode == 2:
  w.apply(8400,0,true)
 elif mode == 3:
  w.apply(10000,3600 if frame%160<73 else 10000,true)
 elif frame < 75:
  w.apply(0,0,true)
 elif frame < 145:
  w.apply(0,9000,true)
 elif frame < 255:
  w.apply(8500,0,true)
 elif frame < 415:
  w.apply(10000,10000 if frame<342 else 2500,true)
 elif frame < 580:
  w.apply(0,0,true)
 else:
  w.apply(0,0,false)
 if not w.advance():
  get_tree().reload_current_scene()
  return
 view.update(w)
 label.text = "Rain %d%%   |   smoothed gust %d%%   |   puddle %d%%   |   %s" % [
  w.rain_target/100, w.wind_bp/100, w.wet_bp/100,"Effects on" if w.enabled else "Effects off"]

func _input(event: InputEvent) -> void:
 if event is InputEventKey and event.pressed and not event.echo:
  match event.keycode:
   KEY_0: mode = 0
   KEY_1: mode = 1
   KEY_2: mode = 2
   KEY_3: mode = 3
   KEY_SPACE: paused = not paused
   KEY_R: get_tree().reload_current_scene()
