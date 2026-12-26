extends Node
## The native 3D handset is lazy: a walk or drive with it pocketed never renders
## the app screen or lens. Settings/media are separate from the coastal save.
const Phone = preload("res://game/yozgand/district_mountable_phone.gd")
var _vehicle_glass:MeshInstance3D
var phone:Node3D
var actor:CharacterBody3D
var district:Node3D
var controls:Control
var session:CanvasLayer
var directory:String
var _focus_requested:=false
var _voice:Node
var _voice_hud:PanelContainer
var _voice_heading:Label
var _voice_ping:Label
var _voice_actions:HBoxContainer
var _voice_status:Label
var _call_note:=""
var _notice_generation:=0
var _app_paused:=false
var _app_focused:=true
var _shown_state:="idle"
var _observed_voice_state:="idle"
var _mute_button:Button
var _pocket_after_call:=false

func setup(owner:CanvasLayer,player:CharacterBody3D,land:Node3D,input:Control,path:String,voice:Node=null)->void:
	session=owner;actor=player;district=land;controls=input;directory=path
	set_physics_process(false)
	if is_instance_valid(voice):
		_voice=voice
		_voice.set_handset_answer_gate(focused_call_recipient)
		if _voice.has_method("set_public_handset_reader"):
			_voice.set_public_handset_reader(public_handset_pose)
		if _voice.has_method("set_public_torch_reader"):
			_voice.set_public_torch_reader(public_torch_on)
		_build_voice_hud()
		_voice.peer_presence_changed.connect(_voice_presence_changed)
		_voice.call_state_changed.connect(_voice_changed)
		_voice.call_status_changed.connect(_voice_notice)
		_voice.ping_changed.connect(_voice_latency)
		_poll_voice()

func _ensure_phone()->void:
	if not is_instance_valid(phone):
		phone=Phone.new()
		phone.save_directory=directory
		phone.district_world=district
		phone.district_order_fleet=session.fleet
		phone.district_voice=_voice
		phone.district_voice_status=_call_note
		add_child(phone)
		phone.setup(actor,null)
		phone.pose_driven_externally=true
		phone.state_changed.connect(_changed)
		phone.app_changed.connect(func(_app:String):_poll_voice())
		phone.screen_changed.connect(func(_enabled:bool):_poll_voice())

func set_vehicle_mount(glass:MeshInstance3D)->void:
	_vehicle_glass=glass
	if is_instance_valid(glass):_ensure_phone()
	if not is_instance_valid(phone):return
	if _voice_is_active() or phone.call_to_ear or phone.call_ear_weight>.001:return
	if glass!=null:
		if is_out():pocket()
		actor.avatar.held_pose_update=Callable()
		actor.avatar.set_phone_pose(Vector3.ZERO,0.)
	phone.set_mount(glass)

func toggle()->void:
	_ensure_phone()
	if phone.mounted():
		if is_out():
			pocket()
			return
		_pocket_after_call=false
		_focus_requested=false
		phone.toggle()
		phone.set_focus(true)
		set_physics_process(true)
		if _incoming():_present_incoming.call_deferred()
		return
	if phone.is_open:
		pocket()
		return
	_pocket_after_call=false
	_focus_requested=false
	# The pose callback runs after the body turns and before its wrist/digits
	# solve, so even an abrupt turn cannot leave the phone in last tick's hand.
	actor.avatar.held_pose_update=_sync_grip
	phone.toggle()
	if _incoming():_present_incoming.call_deferred()
	set_physics_process(true)

func toggle_view()->void:
	if not is_out() or bool(phone.call_to_ear):return
	if phone.mounted():
		pocket()
		return
	if phone.focus_mode:
		_focus_requested=false
		phone.set_focus(false)
	else:
		# Even a quick tap during the draw waits for physical hand contact.
		_focus_requested=not _focus_requested

func pocket()->void:
	if _voice_is_active():return
	_focus_requested=false
	_pocket_after_call=false
	if is_out():phone.put_away()

func public_torch_on()->bool:
	return _app_focused and not _app_paused and is_instance_valid(phone) and is_instance_valid(phone.flashlight) and phone.flashlight.is_visible_in_tree() and not phone.mounted()

func public_handset_pose()->int:
	return phone.public_handset_pose() if _app_focused and not _app_paused and is_instance_valid(phone) else Phone.PUBLIC_POCKET

func is_out()->bool:return is_instance_valid(phone) and phone.is_open

func focused_call_recipient()->bool:
	return not _app_paused and _app_focused and _incoming() and is_out() and phone.focus_mode and phone.screen_on and not bool(phone.call_to_ear) and is_instance_valid(phone.ui) and phone.ui.current_app=="phone"

func _voice_is_active()->bool:
	return is_instance_valid(_voice) and _voice.phone_ready() and _voice.call_state=="active"

func _incoming()->bool:
	return is_instance_valid(_voice) and _voice.phone_ready() and _voice.call_state=="incoming"

func _present_incoming()->void:
	if _incoming() and is_out() and not _app_paused and _app_focused:
		phone.open_app("phone")

func _changed(open:bool,focused:bool)->void:
	controls.phone_focus=open and focused
	controls.reset_input()
	controls.queue_redraw()
	var seated:=is_instance_valid(session.fleet) and bool(session.fleet.aboard)
	var normal_fp:bool=session.fleet._interior if seated else actor.first_person
	actor.avatar.set_phone_camera_active(focused,normal_fp)
	# The ordinary walking FP preference can differ from the active car's camera.
	if not focused:actor.avatar.set_first_person(normal_fp)
	_poll_voice()

func _sync_grip(delta:float)->void:
	var seat_head:=Vector3.INF
	if (is_instance_valid(session.fleet) and session.fleet.aboard) or (is_instance_valid(session.get("taxi_ride")) and session.taxi_ride.aboard):
		seat_head=actor.avatar.phone_head_frame().origin
	if phone.sync_held_pose(delta,actor.avatar.global_rotation.y-PI,true,seat_head):
		actor.avatar.set_phone_pose(phone.hand_target(),phone.grip_weight,phone.grip_basis(),true)

func _physics_process(_delta:float)->void:
	if not is_instance_valid(phone):return
	if phone.mounted() and is_out():
		if phone.focus_mode:phone._update_pose(_delta)
		else:pocket()
	if _pocket_after_call and not _voice_is_active() and float(phone.call_ear_weight)<=.001:
		pocket()
	if not is_out() and is_instance_valid(_vehicle_glass) and not phone.mounted() and not _voice_is_active() and phone.call_ear_weight<=.001:
		phone.set_mount(_vehicle_glass)
	if _focus_requested and phone.is_open and not bool(phone.call_to_ear) and phone.hold_weight>=.999:
		if actor.avatar.phone_contact_ready(phone.hand_target(),phone.model.global_transform):
			phone.set_focus(true)
			_focus_requested=false
	if not phone.is_open and phone.grip_weight<=0.:
		actor.avatar.held_pose_update=Callable()
		set_physics_process(false)

func _build_voice_hud()->void:
	# A compact interactive card on the parent UI, not in the 3D viewport.
	# Creating it does not instantiate or render a pocketed handset.
	_voice_hud=PanelContainer.new()
	_voice_hud.name="DistrictCallCard"
	session.layer_ui.add_child(_voice_hud)
	_promote_hud.call_deferred()
	_voice_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_voice_hud.offset_left=-208.0
	_voice_hud.offset_right=208.0
	_voice_hud.offset_top=14.0
	var body:=StyleBoxFlat.new()
	body.bg_color=Color("#162b25ed")
	body.border_color=Color("#708778")
	body.set_border_width_all(1)
	body.set_corner_radius_all(14)
	body.content_margin_left=16
	body.content_margin_right=16
	body.content_margin_top=10
	body.content_margin_bottom=10
	_voice_hud.add_theme_stylebox_override("panel",body)
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",5)
	_voice_hud.add_child(rows)
	var top:=HBoxContainer.new()
	rows.add_child(top)
	_voice_heading=Label.new()
	_voice_heading.name="DistrictCallHeading"
	_voice_heading.add_theme_font_size_override("font_size",20)
	_voice_heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(_voice_heading)
	_voice_ping=Label.new()
	_voice_ping.name="DistrictCallPing"
	_voice_ping.add_theme_color_override("font_color",Color("#c2dac7"))
	_voice_ping.add_theme_font_size_override("font_size",16)
	top.add_child(_voice_ping)
	_voice_status=Label.new()
	_voice_status.name="DistrictCallStatus"
	_voice_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_voice_status.add_theme_color_override("font_color",Color("#cfdfd2"))
	_voice_status.add_theme_font_size_override("font_size",16)
	rows.add_child(_voice_status)
	_voice_actions=HBoxContainer.new()
	_voice_actions.add_theme_constant_override("separation",10)
	rows.add_child(_voice_actions)
	_voice_hud.hide()

func _promote_hud()->void:
	if is_instance_valid(_voice_hud) and is_instance_valid(session.layer_ui):
		session.layer_ui.move_child(_voice_hud,-1)

func _voice_button(key:String,caption:String,action:Callable,accent:Color)->Button:
	var button:=Button.new()
	button.name=key
	button.text=caption
	button.custom_minimum_size.y=49
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.focus_mode=Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size",18)
	for style_key:String in ["normal","hover","pressed"]:
		var theme_style:=StyleBoxFlat.new()
		theme_style.bg_color=accent if style_key=="normal" else accent.lightened(0.13)
		theme_style.set_corner_radius_all(8)
		button.add_theme_stylebox_override(style_key,theme_style)
	_voice_actions.add_child(button)
	button.pressed.connect(action,CONNECT_DEFERRED)
	return button

func _voice_presence_changed(_present:bool)->void:
	_poll_voice()
	_refresh_phone_voice()

func _voice_changed(state:String)->void:
	if state!=_observed_voice_state and state!="idle":
		_notice_generation+=1
		_call_note=""
	var previous:=_observed_voice_state
	_observed_voice_state=state
	if state=="incoming" and previous!="incoming":
		_present_incoming.call_deferred()
	if state=="active" and previous!="active":
		# The caller may have lowered the phone while waiting. A connected
		# call always raises it for both players, never switching to speaker.
		if is_instance_valid(phone) and phone.mounted():
			phone.set_mount(null)
			actor.avatar.held_pose_update=_sync_grip
		if not is_out():toggle()
		if is_instance_valid(phone):
			_focus_requested=false
			_pocket_after_call=false
			phone.set_call_to_ear(true)
			_changed(true,false)
			set_physics_process(true)
	elif previous=="active" and state!="active" and is_instance_valid(phone):
		_focus_requested=false
		phone.set_call_to_ear(false)
		_pocket_after_call=is_out()
		set_physics_process(true)
	_poll_voice()
	_refresh_phone_voice()

func _voice_notice(text:String)->void:
	_call_note=text
	_notice_generation+=1
	var generation:=_notice_generation
	_poll_voice()
	_refresh_phone_voice()
	if not text.is_empty():
		get_tree().create_timer(6.0).timeout.connect(func():
			if generation==_notice_generation and is_instance_valid(_voice):
				_call_note=""
				_poll_voice()
				_refresh_phone_voice())

func _voice_latency(ms:int)->void:
	if is_instance_valid(_voice_ping):
		_voice_ping.text=("%d мс" % ms) if ms>=0 else "LAN"

func _refresh_phone_voice()->void:
	if is_instance_valid(phone):
		var three:bool=is_instance_valid(_voice) and _voice.has_method("room_player_count") and _voice.room_player_count()>2
		phone.set_district_voice_status("Занги телефонӣ ҳоло танҳо барои ду бозигар дастрас аст. Дар наздикӣ ҳар се метавонанд суҳбат кунанд." if three else _call_note)

func _poll_voice()->void:
	if not is_instance_valid(_voice_hud):return
	var ready:bool=is_instance_valid(_voice) and _voice.phone_ready()
	var state:String=str(_voice.call_state) if ready else "idle"
	var controls_in_hand:bool=is_out() and phone.focus_mode and phone.screen_on and phone.ui.current_app=="phone"
	_voice_hud.visible=ready and (state=="active" or not controls_in_hand) and not _app_paused and _app_focused and (state!="idle" or not _call_note.is_empty())
	if not _voice_hud.visible:return
	_voice_heading.text=str({"incoming":"Дӯсти бозӣ занг мезанад","outgoing":"Ба дӯст занг зада истодааст…","active":"Занги овозӣ бо дӯст"}.get(state,"Занги бозӣ"))
	var note:=_call_note
	if state=="incoming":
		note="Телефонро аз ҷайб бароред, то ба занг ҷавоб диҳед." if not is_out() else ("Барои дидани экран тугмаи камераро пахш кунед." if not phone.focus_mode else "Барои ҷавоб додан «Зангҳо»-ро дар телефон кушоед.")
	_voice_status.text=note
	_voice_status.visible=not note.is_empty()
	_voice_hud.mouse_filter=Control.MOUSE_FILTER_IGNORE if state=="incoming" else Control.MOUSE_FILTER_STOP
	_voice_latency(_voice.phone_ping_ms())
	if _shown_state!=state:
		_shown_state=state
		for item in _voice_actions.get_children():
			_voice_actions.remove_child(item)
			item.queue_free()
		_mute_button=null
		match state:
			"outgoing":
				_voice_button("DistrictCallHangup","Бекор кардан",_voice.call_hangup,Color("#763d43"))
			"active":
				_mute_button=_voice_button("DistrictCallMute","",_toggle_mute,Color("#2e5360"))
				_voice_button("DistrictCallHangup","Қатъи занг",_voice.call_hangup,Color("#763d43"))
		_voice_actions.visible=state in ["outgoing","active"]
	if is_instance_valid(_mute_button):
		_mute_button.text="Микрофон: хомӯш" if _voice.call_muted else "Микрофон: фаъол"

func _toggle_mute()->void:
	if is_instance_valid(_voice) and _voice.call_state=="active":
		_voice.call_set_muted(not _voice.call_muted)
		_poll_voice()
		_refresh_phone_voice()

func _notification(what:int)->void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_app_paused=true
		NOTIFICATION_APPLICATION_FOCUS_OUT:_app_focused=false
		NOTIFICATION_APPLICATION_RESUMED:_app_paused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_app_focused=true
		_:return
	if _app_paused or not _app_focused:pocket()
	_poll_voice()
