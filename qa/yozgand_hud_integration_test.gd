extends SceneTree
var failures:=0
var n:=0

func _initialize()->void:run.call_deferred()
func need(ok:bool,what:String)->void:
	n+=1
	if not ok:failures+=1;printerr("HUD_INTEGRATION_FAIL ",what)

func test_touch(at:Vector2,pressed:bool,id:int)->void:
	var e:=InputEventScreenTouch.new()
	e.position=at;e.index=id;e.pressed=pressed
	root.push_input(e,true)

func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:
		printerr("District title did not offer solo play")
		quit(2)
		return
	solo.pressed.emit()
	for _i in 1600:
		await physics_frame
		var pending:CanvasLayer=current_scene.get("session")
		if is_instance_valid(pending) and is_instance_valid(pending.get("district_map")) and is_instance_valid(pending.get("visit_controls")) and pending.visit_controls.enabled:
			break
	var game:=current_scene as Node3D
	if game==null:quit(2);return
	var s:CanvasLayer=game.session
	if s==null or not is_instance_valid(s.district_map):quit(3);return
	var map:Control=s.district_map
	need(map.visible and not map.is_large_open(),"small map at ordinary startup")
	var player_at:Vector3=s.visitor.global_position
	var yaw:float=s.visitor.yaw
	var small_probe:Vector2=map.mini_center()
	test_touch(small_probe,true,0)
	test_touch(small_probe,false,0)
	await process_frame
	need(map.is_large_open(),"physical touch opens map from the top left")
	need(s.visit_controls.menu_open and not s.menu_button.visible,"modal blocks walking/look and covers menu")
	var close:BaseButton=map.find_child("CloseMap",true,false) as BaseButton
	need(is_instance_valid(close) and close.is_visible_in_tree() and close.get_rect().size.x>=48.,"visible physical ×")
	if is_instance_valid(close):
		var at:=close.get_global_rect().get_center()
		# Verify physical touch at the visible X. Mouse fallback is deliberately
		# not used: original Android screen events must be sufficient.
		test_touch(at,true,0)
		test_touch(at,false,0)
		await process_frame
		need(not map.is_large_open() and map.visible,"X touch closes large map, does not hide minimap")
	need(not s.visit_controls.menu_open and s.menu_button.visible,"walking and menu restored")
	var position:Vector3=s.visitor.global_position
	need(Vector2(player_at.x,player_at.z).distance_to(Vector2(position.x,position.z))<.002 and is_equal_approx(yaw,s.visitor.yaw),"opening and X never move avatar")
	print("DISTRICT_HUD_INTEGRATION ",n-failures,"/",n)
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
