extends SceneTree
## Fresh profile only. Run against the stock game with -- --android-safe-profile.
## These are engine-delivered notifications and touch events, not Android hardware.
var n := 0
var failures := 0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool, note:String)->void:
	n+=1
	if not ok:
		failures+=1
		printerr("FAIL ",note)
	else:print("PASS ",note)

func tick(count:int)->void:
	for i in count:await physics_frame

func back(game:Node)->void:
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)

func tap(vp:Viewport, pos:Vector2, pressed:bool, pointer:int)->void:
	var event:=InputEventScreenTouch.new()
	event.index=pointer;event.pressed=pressed;event.position=pos
	vp.push_input(event,true)

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg") or FileAccess.file_exists("user://orom-startup-stage.txt"):
		printerr("Use a fresh test profile.");quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame;await process_frame
	var game=current_scene
	var m=game.menu
	check(game.mobile_startup_profile,"Android startup profile")
	check(not quit_on_go_back,"Android Back is handled by district before automatic quit")
	m.find_child("SettingsButton",true,false).pressed.emit()
	await tick(2)
	check(m.page=="settings","stock settings button")
	var slider=m.find_child("VolumeSlider",true,false)
	slider.value=.35
	m.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var cfg:=ConfigFile.new()
	check(cfg.load("user://district-start.cfg")==OK and is_equal_approx(float(cfg.get_value("menu","master_volume",-1)),.35),"interrupted volume edit persisted")
	m.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	back(game)
	check(m.page=="home","Back leaves settings instead of quitting")
	if m.page!="home":m._back()
	m.show_friends();back(game)
	check(m.page=="home","Back cancels friends lobby UI")
	if m.page!="home":m._back()
	m.show_code_room();back(game)
	check(m.page=="home","Back dismisses room-code panel")
	if m.page!="home":m._back()
	game._solo()
	check(game._loading,"Solo starts loading")
	back(game)
	check(not game._loading and game.session==null and m.page=="home","Back cancels pending world mount")
	if game._loading:game._exit_to_title()
	await tick(3)
	check(not FileAccess.file_exists("user://orom-startup-stage.txt"),"canceled startup clears recovery journal")
	m.find_child("SoloButton",true,false).pressed.emit()
	for i in 700:
		await process_frame
		if not game._loading and is_instance_valid(game.session) and game.session.active():break
	if not is_instance_valid(game.session) or not game.session.active():
		printerr("FAIL stock Solo did not reach ready");quit(2);return
	var s=game.session; var c=s.visit_controls
	check(not m.visible and game.mount_stage=="ready","real stock Solo ready")
	back(game);check(s.options_panel.visible,"Android Back opens compact pause/options without losing play")
	if not s.options_panel.visible:s._show_options(true)
	back(game);check(not s.options_panel.visible,"Back resumes options")
	s._show_options(false);s.district_map.open_map()
	back(game);check(not s.district_map.is_large_open(),"Back closes large map first")
	s.district_map.close_map();s._set_clean_view(true)
	back(game);check(c.hud_visible and not s.options_panel.visible,"Back reveals HUD from clean view")
	s._set_clean_view(false)
	print("control dims ",c.viewport_size()," enabled=",c.enabled," visible=",c.hud_visible," menu=",c.menu_open," focus=",c.phone_focus," bg?",s._app_paused)
	tap(s.viewport,c.viewport_size()*Vector2(.2,.8),true,4)
	check(c.movement_finger==4,"real screen touch owns walking joystick")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(c.movement_finger==-1 and c.move_vector==Vector2.ZERO,"focus loss clears active walking input")
	tap(s.viewport,c.viewport_size()*Vector2(.2,.8),true,7)
	check(c.movement_finger==-1,"late touch while unfocused is ignored")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	tap(s.viewport,c.viewport_size()*Vector2(.2,.8),true,8)
	check(c.movement_finger==-1,"focus in without resume cannot arm movement")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(c.movement_finger==-1,"resume does not replay a stale touch")
	c.reset_input()
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	tap(s.viewport,c.viewport_size()*Vector2(.2,.8),true,9)
	check(c.movement_finger==-1,"resume without focus cannot arm movement")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	c.reset_input();tap(s.viewport,c.viewport_size()*Vector2(.2,.8),true,5)
	check(c.movement_finger==5,"fresh post-resume touch works")
	tap(s.viewport,c.viewport_size()*Vector2(.2,.8),false,5)
	s.handset.toggle();await tick(50)
	s.handset.toggle_view();await tick(8)
	check(s.handset.phone.focus_mode,"existing camera button focus path")
	s.handset.phone.open_app("calculator")
	back(game);check(s.handset.phone.focus_mode and s.handset.phone.ui.current_app=="","Back returns from calculator to phone home")
	back(game);check(not s.handset.phone.focus_mode and s.handset.is_out(),"Back restores player camera")
	back(game);check(not s.handset.is_out() and not s.options_panel.visible,"Back pockets phone without losing session")
	game.return_to_menu()
	await tick(3)
	check(m.visible and m.page=="home" and game.session==null,"clean title return")
	print("DISTRICT_ANDROID_LIFECYCLE ",n-failures,"/",n)
	game.queue_free();await process_frame;await process_frame
	quit(1 if failures else 0)
