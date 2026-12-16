extends SceneTree
## Test actual user entry and keyboard event wiring under headless without claiming pixels.

var faults: Array[String]=[]

func _initialize() -> void:
 call_deferred("_run")

func _send(code: int,on: bool) -> void:
 var e:=InputEventKey.new()
 e.physical_keycode=code
 e.keycode=code
 e.pressed=on
 Input.parse_input_event(e)
 Input.flush_buffered_events()

func _tick(n: int) -> void:
 for i in n:
  await physics_frame

func _check(ok: bool,why: String) -> void:
 if not ok:
  faults.append(why)

func _run() -> void:
 var packed:=load("res://runtime/stage/driver_demo.tscn") as PackedScene
 if packed==null:
  _check(false,"staged user scene missing")
  _emit({})
  return
 var app:=packed.instantiate()
 root.add_child(app)
 await _tick(145)
 _check(app.ready_drive and app.cars.size()==24 and app.camera is Camera3D,"actual demo mounts 24 bodies")
 if app.cars.size()!=24:
  _emit({})
  return
 _send(KEY_TAB,true)
 await _tick(4)
 _send(KEY_TAB,false)
 await _tick(4)
 var selected: RigidBody3D=app.cars[1]
 _check(app.index==1 and app.hud.text.contains(app.rows[1].fictional_plate),"Tab changes exact selectable row")
 _send(KEY_E,true)
 await _tick(4)
 _send(KEY_E,false)
 await _tick(4)
 _check(app.seat.occupied()==selected,"E claims only detached camera/controls")
 _send(KEY_W,true)
 await _tick(150)
 var f: Dictionary=app.adapter.observe(selected)
 _check(f.forward_speed_m_s>2.0 and f.gear>0,"W launches body by native torque")
 _send(KEY_W,false)
 _send(KEY_SPACE,true)
 await _tick(170)
 _send(KEY_SPACE,false)
 var b: Dictionary=app.adapter.observe(selected)
 _check(absf(float(b.forward_speed_m_s))<.23,"Space applies genuine service braking")
 _send(KEY_R,true)
 await _tick(5)
 _send(KEY_R,false)
 _check(app.wet and app.hud.text.contains("wet"),"R reaches wet road request and HUD")
 _send(KEY_S,true)
 await _tick(125)
 _send(KEY_S,false)
 var r: Dictionary=app.adapter.observe(selected)
 _check(r.forward_speed_m_s<-.85 and r.gear<0,"S produces real reverse after stop")
 _send(KEY_SPACE,true)
 await _tick(165)
 _send(KEY_SPACE,false)
 _send(KEY_E,true)
 await _tick(5)
 _send(KEY_E,false)
 _check(app.seat.occupied()==null,"E releases stopped virtual seat")
 _emit({"staged_yard_actual_instances":app.cars.size(),"model_key":selected.model_key,"checked_selected_instance":selected.instance_id,
  "keys":["Tab","E","W","Space","R","S","Space","E"],
  "forward_speed_m_s":f.forward_speed_m_s,"stopped_speed_m_s":b.forward_speed_m_s,"reverse_speed_m_s":r.forward_speed_m_s,
  "scope":"same staged user scene, actual native queued keyboard signals, no display/pixel/device evidence"})

func _emit(extra: Dictionary) -> void:
 var x:={"engine":Engine.get_version_info().string,"errors":faults,"schema":"orom.lr127.native-keyboard-entry/1"}
 x.merge(extra)
 print("LR127_DEMO "+JSON.stringify(x))
 quit(0 if faults.is_empty() else 2)
