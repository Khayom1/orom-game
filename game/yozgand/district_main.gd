extends Node3D
## One persistent title/network shell; the district only mounts after the
## real menu selection. The archive and its saves remain untouched.
const District = preload("res://game/yozgand/yozgand_real.tscn")
const Session = preload("res://game/yozgand/visit.gd")
const StartMenu = preload("res://game/yozgand/district_start_menu.gd")
const ANDROID_MIC := "android.permission.RECORD_AUDIO"
const LAN_PATH := "res://game/yozgand/district_lan.gd"
var session: CanvasLayer
var menu:Control
var lan:Node
var proximity:Node
var quality:=2
var handset_directory:="user://yozgand-panj/phone"
var _lobby_can_start:=false
var _closing:=false
var _loading:=false
var _mic_requested:=false
var _voice_allowed:=false

func _ready()->void:
	# One stable absolute RPC node path on both peers. LAN is never created or
	# bound on its own: buttons explicitly allocate it or leave it offline.
	var script:=load(LAN_PATH) as Script if ResourceLoader.exists(LAN_PATH,"Script") else null
	if script!=null:
		lan=script.new()
		lan.name="DistrictLAN"
		add_child(lan)
		proximity=preload("res://game/yozgand/district_proximity_voice.gd").new()
		proximity.name="NearbyVoice"
		lan.add_child(proximity)
		lan.lobby_ready.connect(_lobby_ready)
		lan.status_changed.connect(_network_status)
		lan.session_ended.connect(_network_ended)
		lan.game_requested.connect(_network_game)
		lan.guest_departure_ready.connect(_exit_to_title)
	var overlay:=CanvasLayer.new()
	overlay.name="DistrictTitleLayer"
	overlay.layer=125
	add_child(overlay)
	menu=StartMenu.new()
	menu.name="DistrictStartMenu"
	menu.solo_requested.connect(_solo)
	menu.friends_requested.connect(_friends_selected)
	get_tree().on_request_permissions_result.connect(_mic_result)
	menu.host_requested.connect(_host)
	menu.join_requested.connect(_join)
	menu.back_requested.connect(_cancel_lobby)
	menu.lobby_start_requested.connect(_host_start_game)
	menu.settings_changed.connect(_settings_changed)
	overlay.add_child(menu)
	_settings_changed(menu.get_settings())
	menu.show_home()

func _settings_changed(values:Dictionary)->void:
	quality=clampi(int(values.get("quality",2)),0,2)
	get_viewport().scaling_3d_scale=[.72,.85,1.][quality]

func _friends_selected()->void:
	# One system prompt, only after the real Friends button was tapped.
	# No input stream exists in this menu or while a lobby is waiting.
	_voice_allowed=OS.get_name()!="Android" or ANDROID_MIC in OS.get_granted_permissions()
	if not _voice_allowed:
		if not _mic_requested:
			_mic_requested=true
			OS.request_permission(ANDROID_MIC)
		else:
			menu.show_status("Бе иҷозати микрофон ҳам бозӣ кардан мумкин аст.")

func _mic_result(permission:String,granted:bool)->void:
	if permission!=ANDROID_MIC or not _mic_requested:return
	_voice_allowed=granted and ANDROID_MIC in OS.get_granted_permissions()
	if is_instance_valid(proximity):proximity.set_mic_permission(_voice_allowed)
	if not _voice_allowed and is_instance_valid(menu) and menu.visible:
		menu.show_status("Микрофон иҷозат надорад. Метавонӣ бе фиристодани овоз бозӣ кунӣ.")

func _solo()->void:
	if _loading or is_instance_valid(session):return
	_cancel_lobby()
	_mount(false)

func _host()->void:
	if _loading or is_instance_valid(session):return
	if not is_instance_valid(lan):
		menu.show_status("Пайвасти маҳаллӣ дастрас нест.",true)
		return
	_lobby_can_start=false
	var result:Error=lan.host()
	if result!=OK:
		menu.set_connecting(false)
		menu.show_status("Wi-Fi ё нуқтаи дастрасиро фаъол кунед, баъд боз кӯшиш кунед." if result==ERR_UNAVAILABLE else "Сохтани бозии маҳаллӣ муяссар нашуд (%s)."%error_string(result),true)
		return
	menu.show_lobby(lan.local_address_text())
	menu.set_lobby_start_available(true)
	if menu.has_method("set_lobby_peer_present"):menu.set_lobby_peer_present(false)

func _join(address:String)->void:
	if _loading or is_instance_valid(session):return
	if not is_instance_valid(lan):
		menu.show_status("Пайвасти маҳаллӣ дастрас нест.",true)
		return
	menu.set_connecting(true)
	var result:Error=lan.join(address)
	if result!=OK:
		menu.set_connecting(false)
		menu.show_status("Пайваст шудан муяссар нашуд (%s)."%error_string(result),true)

func _lobby_ready(can_start:bool)->void:
	_lobby_can_start=can_start
	if not is_instance_valid(menu) or is_instance_valid(session):return
	if lan.role=="host":
		menu.set_lobby_start_available(true)
		if menu.has_method("set_lobby_peer_present"):menu.set_lobby_peer_present(can_start)
		if can_start:menu.show_status("Дӯст пайваст шуд. «Якҷоя оғоз кардан»-ро зер кунед.")
	else:
		menu.set_connecting(true)
		menu.show_status("Пайваст шудед. Оғози бозиро интизор шавед.")

func _network_status(message:String)->void:
	if is_instance_valid(menu) and not is_instance_valid(session):
		menu.show_status(message)

func _host_start_game()->void:
	if not is_instance_valid(lan) or not lan.start_game():
		menu.show_status("Ҳуҷраи маҳаллӣ ҳоло омода нест.",true)

func _network_game()->void:
	if _loading or is_instance_valid(session) or not is_instance_valid(lan):return
	_mount(true)

func _mount(networked:bool)->void:
	_loading=true
	menu.set_connecting(false)
	menu.hide()
	session=Session.new()
	session.name="DistrictSession"
	if networked:
		session.lan_role=lan.role
		session.primary_spawn_offset=Vector2(0.,-2.4) if lan.role=="guest" else Vector2.ZERO
	add_child(session)
	session.open_primary(self,District)
	if not session.active():
		_loading=false
		return_to_menu("Кушодани ноҳияи Ёзғанд–Панҷ муяссар нашуд.")
		return
	if networked:
		var scene:CanvasLayer=session
		var resume:Array=lan.take_resume_checkpoint()
		var condition:PackedByteArray=lan.take_resume_condition()
		if not resume.is_empty():await scene.restore_guest_checkpoint(resume,condition)
		if not is_instance_valid(scene) or scene!=session or scene.is_queued_for_deletion():return
		lan.mount_world(session.world,session.visitor)
		if lan.has_method("mount_fleet"):lan.mount_fleet(session.fleet)
		proximity.mount_session(session,_voice_allowed)
	_loading=false

func _cancel_lobby()->void:
	if is_instance_valid(proximity):proximity.reset_session()
	if not is_instance_valid(lan) or lan.role.is_empty():return
	_closing=true
	lan.leave()
	_closing=false
	_lobby_can_start=false

func _network_ended(reason:String)->void:
	if _closing:return
	_lobby_can_start=false
	return_to_menu(reason)

func return_to_menu(reason:String="")->void:
	if reason.is_empty() and is_instance_valid(lan) and lan.finish_guest_departure():
		# The final position receipt may take a fraction of a second. The
		# user's microphone and call end at the exit tap, not at the ACK.
		lan.call_hangup()
		if is_instance_valid(proximity):proximity.reset_session()
		return
	_exit_to_title(reason)

func _exit_to_title(reason:String="")->void:
	_cancel_lobby()
	if is_instance_valid(session):
		session.hide()
		session.process_mode=Node.PROCESS_MODE_DISABLED
		session.queue_free()
		session=null
	_loading=false
	menu.show()
	if reason.is_empty():
		menu.show_home()
	else:
		menu.show_friends()
		menu.set_connecting(false)
		menu.show_status(reason,true)

func reset_district()->void:
	return_to_menu()
