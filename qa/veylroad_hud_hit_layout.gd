extends SceneTree
## Real district HUD geometry and hit resolver across landscape layouts;
## not a physical touchscreen/render-quality check.
const HUD=preload("res://game/yozgand/visit_controls.gd")
var tests:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	tests+=1;if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var hud:=HUD.new();root.add_child(hud)
	hud.has_handset=true
	for size:Vector2i in [Vector2i(720,480),Vector2i(1280,720),Vector2i(2340,1080)]:
		root.size=size;await process_frame;await process_frame
		var note:=str(root.size)
		hud.vehicle_mode=false;hud.driver_controls=false;hud.phone_focus=false;hud.range_selector_active=false;hud.hud_visible=true;hud.context_action=&"";hud.set_recovery_available(true)
		var centers:Dictionary=hud.action_centers()
		var phone:Vector2=centers[&"phone"];var camera:Vector2=centers[&"camera"]
		ck(hud._action_at(phone)==&"phone" and hud._action_at(camera)==&"camera",note+" normal phone and camera are distinct")
		ck(hud._action_at(phone.lerp(camera,.49))==&"phone" and hud._action_at(phone.lerp(camera,.51))==&"camera",note+" ambiguous touch goes to nearest visible icon")
		ck(hud._action_at(centers[&"context"])==&"",note+" hidden contextual action cannot receive a tap")
		ck(centers.has(&"recovery_drop") and centers[&"recovery_drop"].y<root.size.y*.2 and hud._action_at(centers[&"recovery_drop"])==&"recovery_drop",note+" top recovery icon only on foot")
		hud.phone_focus=true;centers=hud.action_centers()
		ck(centers.size()==2 and centers.has_all([&"phone",&"camera"]),note+" only phone/camera controls while handset focused")
		hud.phone_focus=false;hud.vehicle_mode=true;hud.driver_controls=false;centers=hud.action_centers()
		ck(centers.has(&"exit_vehicle") and not centers.has(&"accelerate") and not centers.has(&"brake"),note+" passenger cannot see driver controls")
		hud.driver_controls=true;hud.range_selector_active=true;centers=hud.action_centers()
		ck(centers.has_all([&"accelerate",&"brake",&"reverse",&"engine_power",&"exit_vehicle"]),note+" actual driver only has the required controls")
		for action:StringName in centers:
			var at:Vector2=centers[action]
			ck(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(at) and hud._action_at(at)==action,note+" active icon reachable "+str(action))
		hud.range_popup_open=true
		for action:StringName in hud.RANGE_ACTIONS:
			ck(hud._action_at(hud.action_centers()[action])==action,note+" exact transmission choice "+str(action))
		hud.range_popup_open=false
		hud.hud_visible=false
		ck(hud._action_at(phone)==&"",note+" hidden HUD never reacts")
	print("VEYLROAD_HUD_LAYOUT ",tests-failures,"/",tests)
	quit(1 if failures else 0)
