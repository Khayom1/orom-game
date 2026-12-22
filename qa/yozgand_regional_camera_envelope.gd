extends SceneTree
const Vision=preload("res://game/yozgand/regional_traffic_visibility.gd")
class Session extends CanvasLayer:
	var handset:Node
class Handset extends Node:
	var phone:Node
class Phone extends Node:
	var camera_viewport:SubViewport
	var lens:Camera3D
var n:=0
var f:=0
func expect(ok:bool,label:String)->void:
	n+=1
	if not ok:f+=1;printerr("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
	root.size=Vector2i(1280,720)
	var land:=Node3D.new();root.add_child(land)
	var cam:=Camera3D.new();land.add_child(cam);cam.position=Vector3(0,1.35,0);cam.current=true
	var s:=Session.new();root.add_child(s)
	var h:=Handset.new();s.add_child(h);s.handset=h
	var p:=Phone.new();h.add_child(p);h.phone=p
	var v:=SubViewport.new();v.size=Vector2i(256,144);p.add_child(v);p.camera_viewport=v
	var lens:=Camera3D.new();v.add_child(lens);p.lens=lens
	lens.position=Vector3(0,1.2,0);lens.rotation.y=PI;lens.current=true
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	await process_frame;await physics_frame;await process_frame
	var front:=Vector3(0,0,-14.);var rear:=Vector3(0,0,15.)
	expect(Vision.observed(s,land,front),"ordinary screen sees traffic")
	expect(not Vision.observed(s,land,rear),"inactive phone cannot prevent off-camera admission")
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	expect(Vision.observed(s,land,rear),"active phone can see an offscreen passing car")
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var x:Vector3=cam.project_position(Vector2(1279.5,360),14.)
	var edge:=Vector3(x.x+1.05,0.,x.z)
	expect(not cam.is_position_in_frustum(edge+Vector3.UP*.9) and Vision.observed(s,land,edge),"body's near edge is protected even when its origin is offscreen")
	expect(not Vision.observed(s,land,edge+Vector3(7.,0.,0.)),"passing beyond the complete envelope is not falsely held")
	expect(Vision.observed(s,land,Vector3.ZERO),"camera inside the close body envelope is protected")
	print("REGIONAL_CAMERAS ",n-f,"/",n);quit(0 if f==0 else 1)
