extends Node3D
const Response = preload("res://response.gd")
const Visuals = preload("res://visuals.gd")
const Sequence = preload("res://sequence.gd")
var response := Response.new()
var visuals := Visuals.new()
var frame := 0
var paused := false
var status: Label
var rock_cue := "Awaiting throw"

func _ready() -> void:
 var water_y := 0.12 if "--raised" in OS.get_cmdline_user_args() else 0.0
 add_child(response)
 add_child(visuals)
 if not response.setup(water_y) or not visuals.setup(response):
  push_error("Shoreline fixture initialization: "+visuals.error)
  get_tree().quit(3)
  return
 var camera := Camera3D.new()
 add_child(camera)
 camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera.size = 10.3
 camera.position = Vector3(0.20,11.5,9.2)
 camera.look_at(Vector3(0,0,-0.62),Vector3.UP)
 camera.current = true
 var canvas := CanvasLayer.new()
 add_child(canvas)
 var title := Label.new()
 title.text = "OROM  /  SHORELINE RESPONSES"
 title.position = Vector2(25,15)
 title.add_theme_font_size_override("font_size",23)
 title.add_theme_color_override("font_color",Color("f1e6d1"))
 canvas.add_child(title)
 status = Label.new()
 status.position = Vector2(26,47)
 status.add_theme_color_override("font_color",Color("cadfd7"))
 canvas.add_child(status)
 var keys := Label.new()
 keys.text = "Space: pause    R: replay    |    local fixture, not game shoreline"
 keys.position = Vector2(26,643)
 keys.add_theme_color_override("font_color",Color("cadfd7"))
 canvas.add_child(keys)

func _input(event: InputEvent) -> void:
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode == KEY_SPACE:
   paused = not paused
  elif event.keycode == KEY_R:
   get_tree().reload_current_scene()

func _physics_process(_delta: float) -> void:
 if status == null or paused:
  return
 if frame >= 390:
  frame = 0
  rock_cue = "Awaiting throw"
 frame += 1
 if not response.advance():
  get_tree().reload_current_scene()
  return
 Sequence.run(response,frame)
 if not response.last_event.is_empty():
  rock_cue = "%s (%d skip%s)" % [response.last_event.kind.capitalize(),
   response.last_event.skip_count,"" if response.last_event.skip_count == 1 else "s"]
 visuals.update(response)
 status.text = "Dry / wet tracks   •   water %.2f m   •   %s" % [response.water_y,rock_cue]
