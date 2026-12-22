extends SceneTree
## Native compatibility probe. Run in two separate game processes; a released
## old project can load this same standalone QA script by absolute path.
## -- host|guest shared_folder expected=accept|reject port
var common:String
func flag(name:String)->void:
	var f:=FileAccess.open(common.path_join(name),FileAccess.WRITE)
	f.store_string("1")
	f.close()
func has_flag(name:String)->bool:return FileAccess.file_exists(common.path_join(name))
func wait_for(condition:Callable,t:float)->bool:
	var limit:=Time.get_ticks_msec()+int(t*1000.)
	while not condition.call() and Time.get_ticks_msec()<limit:await create_timer(.03).timeout
	return bool(condition.call())
func _initialize()->void:run.call_deferred()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or args[0] not in ["host","guest"] or args[2] not in ["accept","reject"]:
		quit(2);return
	common=args[1]
	var accept:=args[2]=="accept"
	var host:=args[0]=="host"
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var game:=current_scene
	var lan:Node=game.get("lan")
	var result:=false
	var completed:=false
	lan.session_port=int(args[3])
	var menu:Control=game.menu
	var friends:=menu.find_child("FriendButton",true,false) as Button
	if not is_instance_valid(friends):quit(2);return
	friends.pressed.emit()
	await process_frame
	await process_frame
	if host:
		lan.bind_address="127.0.0.1"
		var h:=menu.find_child("HostButton",true,false) as Button
		h.pressed.emit()
		await process_frame
		if lan.role!="host":quit(2);return
		flag("listening")
		completed=await wait_for(func():return has_flag("guestobserved"),16.)
		result=lan.guest_count()==(1 if accept else 0) and game.session==null
		flag("hostobserved")
	else:
		if not await wait_for(func():return has_flag("listening"),12.):quit(2);return
		var ip:=menu.find_child("HostAddress",true,false) as LineEdit
		ip.text="127.0.0.1"
		var j:=menu.find_child("JoinButton",true,false) as Button
		j.pressed.emit()
		await process_frame
		if lan.phase!="connecting":quit(2);return
		completed=await wait_for(func():return lan.phase=="lobby" or lan.phase=="idle",12.)
		result=(lan.phase=="lobby" and lan.local_slot==1) if accept else (lan.phase=="idle" and lan.local_slot==-1 and game.session==null)
		flag("guestobserved")
		if not await wait_for(func():return has_flag("hostobserved"),6.):completed=false
	print("FLEET_VERSION_LOBBY ",args[0]," ",args[2]," protocol=",lan.VERSION," ok=",result and completed)
	game.queue_free()
	for i in 10:await process_frame
	quit(0 if result and completed else 1)
