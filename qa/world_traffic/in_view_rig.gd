extends SceneTree
## Real Camera3D frustum, production manager selection, instrumented lightweight
## skins. Independent eligibility test: this does not claim a phone screenshot.
const Road:=preload("res://game/yozgand/regional_traffic.gd")
class ProbeSkin extends RefCounted:
 var near_model:=false
 func set_detail(on:bool)->bool:
  near_model=on;return true
class Example extends RefCounted:
 var body:=Node3D.new()
 var skin_root:=Node3D.new()
 var spec:Dictionary={}
 var skin:=ProbeSkin.new()
class Session extends CanvasLayer:
 var visitor:=Node3D.new()
 var handset:Node
func _initialize()->void:
 run.call_deferred()
func run()->void:
 var w:=Node3D.new();root.add_child(w)
 var v:=Session.new();root.add_child(v);w.add_child(v.visitor)
 var cam:=Camera3D.new();w.add_child(cam);cam.position=Vector3(0.,1.,0.);cam.make_current()
 var m:=Road.new();w.add_child(m);m.set_physics_process(false);m.world=w;m.visit=v
 var a:=Example.new();w.add_child(a.body);a.body.add_child(a.skin_root);a.body.position=Vector3(0,0,8)
 var b:=Example.new();w.add_child(b.body);b.body.add_child(b.skin_root);b.body.position=Vector3(0,0,-9)
 m.live={1:a,2:b};m._detail_owner=weakref(a);a.skin.near_model=true
 await process_frame;m.refresh_visual_tier()
 var pass1:=b.skin.near_model and not a.skin.near_model
 cam.rotation.y=PI;await physics_frame;m.refresh_visual_tier()
 var held:=b.skin.near_model and not a.skin.near_model
 for i in 36:await physics_frame
 m.refresh_visual_tier()
 var pass2:=a.skin.near_model and not b.skin.near_model
 cam.rotation.y=0.;b.body.position.z=-31.;await process_frame;m.refresh_visual_tier()
 var pass3:=a.skin.near_model and not b.skin.near_model
 m.live.clear()
 print("VISIBLE_RIG old_behind_released=",pass1," quick_look_retained=",held," turn_tracks_visible=",pass2," outside_near_budget_unchanged=",pass3)
 quit(int(not(pass1 and held and pass2 and pass3)))
