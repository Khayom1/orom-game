extends Node3D
## In-world handset, real offscreen world camera, local media and app services.
signal state_changed(open: bool, focused: bool)
signal notification_requested(text: String)
signal app_changed(app: String)
signal screen_changed(enabled: bool)
const PhoneModel = preload("res://game/phone_model.gd")
const CharacterVisual = preload("res://game/character_visual.gd")
const PhoneUI = preload("res://game/phone_ui.gd")
const PhoneStore = preload("res://game/phone_store.gd")
const PhoneVideo = preload("res://game/phone_video.gd")
const Climate = preload("res://game/climate.gd")
const SCREEN_SIZE := Vector2i(480,1000)
const CAMERA_SIZE := Vector2i(360,640)
const RECORD_LIMIT := 12.0
var player: Node3D
var district_world: Node3D
var district_order_fleet: Node
var climate: RefCounted
var soundscape: Node
var life: Node
var lodges: Node
var lan: Node
var district_voice: Node
var district_voice_status := ""
var rural_life: Node
var products: Node
var store:=PhoneStore.new()
var ui: Control
var screen_viewport: SubViewport
var camera_viewport: SubViewport
var lens: Camera3D
var focus_camera: Camera3D
var _grip_frame := PhoneModel.player_grip_frame()
var model: Node3D
var screen_mesh: MeshInstance3D
var flashlight: SpotLight3D
var flashlight_enabled:=false
var is_open:=false
var focus_mode:=false
var _local_phone_views:=false
var call_to_ear:=false
var call_ear_weight:=0.0
var _call_started_in_first_person:=false
var _call_view_pose:=Transform3D.IDENTITY
var screen_on:=true
var hold_weight:=0.0
var grip_weight:=0.0
var pose_driven_externally:=false
var _seated_head:=Vector3.INF # only supplied by actual district seats
var _gesture_weight:=0.0
var _pose_settled:=false
var _body_heading:=0.0
var _lift_allowed:=true
var selfie:=false
var camera_mode:="photo"
var recording:=false
var record_seconds:=0.0
var music_tracks: Array[Dictionary]=[
	{"title":"Сайри Сарбанд","file":"res://assets/phone/music/sarband.ogg"},
	{"title":"Шодии соҳил","file":"res://assets/phone/music/joy.ogg"},
	{"title":"Шоми ором","file":"res://assets/phone/music/evening.ogg"}]
var music: AudioStreamPlayer
var _track:=0
var _battery_cache:=-1
var _battery_refresh:=0
var _record_started_usec:=0
var _record_last_usec:=0
var _previous_camera: Camera3D
# Public animation only. No file, screen contents, contact, call audio or lens image.
const PUBLIC_POCKET:=0
const PUBLIC_HAND:=1
const PUBLIC_EAR:=2
const PUBLIC_AIM:=3
const PUBLIC_SHUTTER:=4
var _public_shutter_until_ms:=-1
var _photo_pending:=false
var _photo_generation:=0
var _capture_busy:=false
var _video: RefCounted
var _record_interval:=0.0
var _camera_yaw:=0.0
var _camera_pitch:=-0.03
var _save_delay:=-1.0
var _clock:=0.0
var _background:=false
var _application_paused:=false
var _application_focused:=true
var _playing_video: RefCounted
var _playing_file:=""
var _playing:=false
var _play_position:=0.0
var _last_video_frame:=-1
var _gallery_texture: ImageTexture
var _last_touch:={}
var _touch_owners:={}
var _primary_touch:=-1
var _mouse_owner:=false
var _screen_mouse_inside:=false
var _extra_shared_points: Array[Dictionary]=[]
var _pending_map_focus: Variant=null
var _thumbnail_cache:={}
var save_directory:="user://phone"

func setup(body: Node3D, climate_model: RefCounted, audio: Node = null, world_life: Node = null, buildings: Node = null) -> void:
	name="Phone"
	_grip_frame=PhoneModel.player_grip_frame(is_instance_valid(district_world))
	player=body;climate=climate_model;soundscape=audio;life=world_life;lodges=buildings
	store.location_title=phone_location()
	store.setup(save_directory)
	screen_viewport=SubViewport.new();screen_viewport.name="PhoneScreen";screen_viewport.size=SCREEN_SIZE
	screen_viewport.disable_3d=true;screen_viewport.transparent_bg=false
	screen_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	screen_viewport.gui_disable_input=false;screen_viewport.handle_input_locally=true
	add_child(screen_viewport)
	camera_viewport=SubViewport.new();camera_viewport.name="PhoneWorldCamera";camera_viewport.size=CAMERA_SIZE
	camera_viewport.world_3d=get_viewport().world_3d
	camera_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	camera_viewport.msaa_3d=Viewport.MSAA_DISABLED
	camera_viewport.audio_listener_enable_3d=false;camera_viewport.audio_listener_enable_2d=false
	add_child(camera_viewport)
	lens=Camera3D.new();lens.name="RealWorldLens";lens.fov=78; lens.near=0.06; lens.far=640
	lens.cull_mask=0xFFFFF & ~PhoneModel.LAYER
	camera_viewport.add_child(lens);lens.current=true
	model=Node3D.new();model.name="HeldPhone";add_child(model)
	var built:Dictionary=PhoneModel.build(model,screen_viewport.get_texture())
	screen_mesh=built.screen
	focus_camera=Camera3D.new();focus_camera.name="PhoneFocus";focus_camera.position=Vector3(0,0,0.244)
	focus_camera.near=0.008;focus_camera.far=640;focus_camera.fov=43
	model.add_child(focus_camera)
	var avatar:=player.get("avatar") as Node3D
	if is_district() and is_instance_valid(avatar) and avatar.has_method("configure_local_phone_views"):
		_local_phone_views=avatar.configure_local_phone_views()
		if _local_phone_views:
			# The visual display camera can be physically inside the skull
			# when the player lifts the phone. Cull only the local full body
			# here; show its real hand via the matched headless arms rig.
			focus_camera.cull_mask &= ~CharacterVisual.LOCAL_PHONE_BODY_LAYER
			# Billboard arms must not double up in a selfie. The regular
			# world retains the original character for photos and phone calls.
			lens.cull_mask &= ~CharacterVisual.LOCAL_PHONE_ARMS_LAYER
	flashlight=SpotLight3D.new();flashlight.name="PhoneFlashlight";flashlight.position=Vector3(-0.008,0.043,-0.007)
	flashlight.spot_range=12;flashlight.spot_angle=31;flashlight.light_energy=0.9;flashlight.light_color=Color("e3efff")
	flashlight.shadow_enabled=false;flashlight.visible=false;model.add_child(flashlight)
	# Keep the handset's own volume as a source gain under the game's Music
	# category. Routing to Master bypassed the main music mute, including in-car
	# playback. Isolated phone scenes may precede the world mixer setup.
	if AudioServer.get_bus_index("Music")<0:
		AudioServer.add_bus();AudioServer.set_bus_name(AudioServer.bus_count-1,"Music")
	music=AudioStreamPlayer.new();music.name="PhoneOfflineMusic";music.bus="Music";add_child(music)
	music.finished.connect(func():music_next(1))
	set_volume(float(store.settings.volume),false)
	ui=PhoneUI.new();screen_viewport.add_child(ui);ui.setup(self)
	model.visible=false
	set_brightness(float(store.settings.brightness),false)
	_pose_settled=false
	_update_pose(0)

func toggle() -> void:
	if is_open:put_away()
	else:
		is_open=true;screen_on=true
		_pose_settled=false
		_update_viewports()
		state_changed.emit(is_open,focus_mode)

func put_away() -> void:
	if call_to_ear:return
	if recording:stop_recording()
	_cancel_photo_capture()
	set_focus(false)
	is_open=false
	gallery_stop()
	camera_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	screen_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_drop_pointer_owners()
	state_changed.emit(is_open,focus_mode)

func set_focus(focused: bool) -> void:
	if focused and (call_to_ear or call_ear_weight>.001):return
	if focused and not is_open:toggle()
	if focused==focus_mode:return
	focus_mode=focused
	if _local_phone_views:
		# Apply the skin before switching cameras, not a later physics tick.
		player.avatar.set_phone_camera_active(focused,bool(player.first_person))
	if focused:
		_previous_camera=get_viewport().get_camera_3d()
		focus_camera.current=true
	else:
		if is_instance_valid(_previous_camera):_previous_camera.current=true
		elif is_instance_valid(player) and player.get("camera")!=null:player.camera.current=true
		_drop_pointer_owners()
	state_changed.emit(is_open,focus_mode)

func set_call_to_ear(active:bool)->void:
	if call_to_ear==active or not is_instance_valid(player) or not is_district():return
	var avatar:Node3D=player.get("avatar")
	if not is_instance_valid(avatar):return
	call_to_ear=active
	if active:
		if recording:stop_recording()
		_cancel_photo_capture()
		gallery_stop()
		if call_ear_weight<=.001:_call_started_in_first_person=bool(player.first_person)
		if player.first_person:
			player.first_person=false
		avatar.phone_ear_pose_update=_apply_call_pose
		if not is_open:toggle()
		if focus_mode:set_focus(false)
		else:state_changed.emit(is_open,false)
	_update_viewports()


static func ear_phone_transform(avatar:Node3D)->Transform3D:
	# Imported Bip01 Head: +X is up the skull, +Y towards the face, and
	# +Z left. Align the physical top earpiece to the player mesh's right ear.
	var head:Transform3D=avatar.phone_head_frame()
	var normal:Vector3=(head.basis.z-head.basis.x*.08).normalized()
	var up:Vector3=(head.basis.x*.78-head.basis.y*.63).slide(normal).normalized()
	var frame:=Basis(up.cross(normal),up,normal).orthonormalized()
	var ear:Vector3=head*Vector3(.094,-.029,-.115)
	var speaker:=Vector3(0,.0776,.0041)
	return Transform3D(frame,ear-frame*speaker)


func _apply_call_pose()->void:
	var avatar:Node3D=player.get("avatar")
	avatar.set_phone_ear_blend(call_ear_weight)
	if call_ear_weight<=.0:
		if not call_to_ear:
			avatar.phone_ear_pose_update=Callable()
			if _call_started_in_first_person:player.first_person=true
			_call_started_in_first_person=false
			_update_viewports()
		return
	var ear:=ear_phone_transform(avatar)
	var ease:=smoothstep(.0,1.,call_ear_weight)
	var position:=_call_view_pose.origin.lerp(ear.origin,ease)
	# Arc a few centimetres out around the cheek instead of cutting through it.
	var out:Vector3=-ear.basis.z
	position+=out*(.077*sin(PI*ease))
	var basis:=_call_view_pose.basis.slerp(ear.basis,ease).orthonormalized()
	model.global_transform=Transform3D(basis,position)
	model.visible=true
	avatar.set_phone_pose(hand_target(),grip_weight,grip_basis(),true)


func back() -> void:
	if not screen_on:set_screen(true)
	elif focus_mode:ui.back()
	elif is_open:put_away()

func set_screen(enabled: bool) -> void:
	screen_on=enabled
	ui.visible=enabled
	screen_changed.emit(enabled)
	if not enabled:
		if is_instance_valid(ui._map):_drop_pointer_owners()
		_cancel_photo_capture()
		if recording:stop_recording()
	_apply_brightness()
	_update_viewports()

func hand_target() -> Vector3:
	return model.to_global(_grip_frame * PhoneModel.GRIP_OFFSET) if is_instance_valid(model) else global_position

func grip_basis() -> Basis:
	return model.global_basis * _grip_frame.basis if is_instance_valid(model) else Basis.IDENTITY

func open_app(id: String) -> void:
	if not is_open:toggle()
	if not screen_on:set_screen(true)
	ui.open_app(id)

func on_app_changed(_app: String) -> void:
	app_changed.emit(_app)
	if _app!="camera":
		_cancel_photo_capture()
		if recording:stop_recording()
	_update_viewports()

func _update_viewports() -> void:
	if screen_viewport==null:return
	screen_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS if is_open and screen_on and not _background and not call_to_ear and call_ear_weight<=.001 else SubViewport.UPDATE_DISABLED
	camera_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS if is_open and screen_on and ui!=null and ui.current_app=="camera" and not _background and not call_to_ear and call_ear_weight<=.001 else SubViewport.UPDATE_DISABLED

func sync_held_pose(delta: float, facing: float, can_lift:=true, seat_head:=Vector3.INF) -> bool:
	# The player's evaluated body rotation, handset transform and wrist target
	# are sampled in one physics pose. An idle/process pass must not move the
	# phone again after the skin has already solved its hand contact.
	pose_driven_externally=true
	_body_heading=facing
	_seated_head=seat_head
	_lift_allowed=can_lift
	return _update_pose(delta)

func _update_pose(delta: float) -> bool:
	if player==null or model==null:return false
	# Once the release pose has been delivered, neither the concealed handset
	# nor its disabled lens needs a transform write. Opening immediately wakes
	# this path; service timers, saves, music and LAN remain in their own loops.
	if _pose_settled and not is_open:return false
	# Reach the actual trouser pocket before lifting the handset. Reversing
	# this single gesture lowers the phone before releasing the hand, including
	# an interrupted opening. Both curves are continuous and bounded.
	_gesture_weight=move_toward(_gesture_weight,1.0 if is_open else 0.0,delta/0.46)
	if is_open and not _lift_allowed:_gesture_weight=minf(_gesture_weight,0.40)
	grip_weight=smoothstep(0.0,0.40,_gesture_weight)
	hold_weight=smoothstep(0.40,1.0,_gesture_weight)
	var ease:=hold_weight
	var facing:=_body_heading if pose_driven_externally else (float(player.get("yaw")) if player.get("yaw")!=null else player.rotation.y)
	var rotation_basis:=Basis(Vector3.UP,facing)
	# .76m put the required wrist twenty centimetres beyond this imported
	# arm's reach. The pocket mouth at .98m is reachable by the actual skin.
	var pocket:=Vector3(0.21,0.98,-0.06)
	# Switching lenses must keep the same reachable grip. Extending the whole
	# handset for a selfie exceeded the arm's reach and moved the focus camera
	# into the forearm, covering the screen even after its entry contact check.
	# Present the glass to the eyes, not toward the ground. A vertical
	# handset at chest height forced the wrist into a near-right-angle fold.
	var held:=Vector3(.14,1.40,-.31)
	if bool(player.get("sitting")):held.y-=0.29;pocket.y-=0.26
	var pose:=Transform3D(rotation_basis,player.global_position)
	if _seated_head.is_finite():
		pose.origin=_seated_head
		held=Vector3(.115,-.17,-.27)
		pocket=Vector3(.19,-.50,-.035)
	model.global_position=pose*(pocket.lerp(held,ease)+Vector3(0,sin(_clock*1.55)*0.0008*ease,0))
	model.global_basis=rotation_basis*Basis(Vector3.UP,-.27*ease)*Basis(Vector3.RIGHT,lerpf(-.90,-.58,ease))*Basis(Vector3.FORWARD,lerpf(-.36,.015,ease))
	model.visible=hold_weight>0.006
	_call_view_pose=model.global_transform
	if call_to_ear or call_ear_weight>.0:
		# Finish the draw from a pocket before lifting to the ear. On the
		# return, retrace the same path to the chest before putting it away.
		var goal:=1.0 if call_to_ear and hold_weight>=.999 else 0.0
		call_ear_weight=move_toward(call_ear_weight,goal,delta/(.40 if goal>0. else .32))
		flashlight.visible=false
		return true
	if lens!=null:
		lens.global_position=model.to_global(PhoneModel.FRONT_LENS if selfie else PhoneModel.REAR_LENS)
		if selfie:
			# Frame the face from the physical front lens at the same held distance;
			# changing optics must not stretch the avatar's arm or move its grip.
			var face:Vector3=_seated_head if _seated_head.is_finite() else player.global_position+Vector3(0,1.60 if not bool(player.get("sitting")) else 1.30,0)
			lens.look_at(face,Vector3.UP)
			lens.fov=90.0 if camera_mode!="portrait" else 74.0
		else:
			lens.global_basis=Basis(Vector3.UP,facing+_camera_yaw)*Basis(Vector3.RIGHT,_camera_pitch)
			lens.fov=78.0 if camera_mode!="portrait" else 43.0
	flashlight.visible=flashlight_enabled and is_open
	# Return true on the final pocket tick too: the avatar must receive zero
	# grip once before later settled ticks skip that redundant pose assignment.
	_pose_settled=not is_open and _gesture_weight==0.0
	return true

func _process(delta: float) -> void:
	if ui==null or _background:return
	_clock+=delta
	if not pose_driven_externally:_update_pose(delta)
	if _save_delay>=0:
		_save_delay-=delta
		if _save_delay<0:store.save()
	ui.active_tick(delta)
	if is_open and screen_on:ui.live_tick(delta)
	if recording:
		record_seconds=float(Time.get_ticks_usec()-_record_started_usec)/1000000.0
		_record_interval=float(Time.get_ticks_usec()-_record_last_usec)/1000000.0
		if record_seconds>=RECORD_LIMIT:stop_recording()
		elif _record_interval>=0.1 and not _capture_busy:
			_record_last_usec=Time.get_ticks_usec()
			_capture_video_frame(_record_interval);_record_interval=0
	if _playing and _playing_video!=null:
		_play_position+=delta
		var index:=int(_play_position*_playing_video.frame_rate)
		if index>=_playing_video.frame_count():_playing=false;return
		if index!=_last_video_frame:
			_last_video_frame=index
			var picture:Image=_playing_video.frame(index)
			if picture!=null:_gallery_texture=ImageTexture.create_from_image(picture)

func _input(event: InputEvent) -> void:
	if handle_input(event):get_viewport().set_input_as_handled()

func handle_input(event: InputEvent) -> bool:
	if not is_open or not focus_mode or _background:return false
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode==KEY_ESCAPE:back();return true
		var focused:=screen_viewport.gui_get_focus_owner()
		if event.keycode in [KEY_P,KEY_C] and not (focused is LineEdit or focused is TextEdit):return false
		screen_viewport.push_input(event,true)
		return screen_viewport.is_input_handled()
	if event is InputEventScreenTouch:
		var point:=screen_coordinates(event.position)
		if event.pressed:
			if point.x<0:return false
			var map_touch:bool=ui.current_app=="maps" and is_instance_valid(ui._map) and ui._map.get_global_rect().has_point(point)
			if map_touch:_touch_owners[event.index]="map"
			elif _primary_touch<0:_primary_touch=event.index;_touch_owners[event.index]="mouse"
			else:_touch_owners[event.index]="ignored"
			_last_touch[event.index]=point
		elif not _touch_owners.has(event.index):return false
		if not screen_on and event.pressed:set_screen(true);_touch_owners[event.index]="ignored";return true
		var kind:String=_touch_owners.get(event.index,"ignored")
		if kind=="map":
			var copy:=event.duplicate() as InputEventScreenTouch
			copy.position=point if point.x>=0 else Vector2(_last_touch.get(event.index,Vector2.ZERO))
			if point.x<0:copy.canceled=true
			screen_viewport.push_input(copy,true)
		elif kind=="mouse":
			var mouse:=InputEventMouseButton.new()
			mouse.position=point;mouse.global_position=point
			mouse.button_index=MOUSE_BUTTON_LEFT;mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if event.pressed else 0
			mouse.pressed=event.pressed
			_mouse_enter_screen();screen_viewport.push_input(mouse,true)
		if not event.pressed:
			_touch_owners.erase(event.index);_last_touch.erase(event.index)
			if event.index==_primary_touch:_primary_touch=-1
		return true
	if event is InputEventScreenDrag:
		if not _touch_owners.has(event.index):return false
		var point:=screen_coordinates(event.position)
		if point.x<0:return true
		var kind:String=_touch_owners[event.index]
		var relative:=point-Vector2(_last_touch.get(event.index,point))
		_last_touch[event.index]=point
		if kind=="map":
			var copy:=event.duplicate() as InputEventScreenDrag
			copy.position=point;copy.relative=relative;copy.screen_relative=relative
			screen_viewport.push_input(copy,true)
		elif kind=="mouse":
			var mouse:=InputEventMouseMotion.new()
			mouse.position=point;mouse.global_position=point;mouse.relative=relative;mouse.screen_relative=relative
			mouse.button_mask=MOUSE_BUTTON_MASK_LEFT
			_mouse_enter_screen();screen_viewport.push_input(mouse,true)
		return true
	if event is InputEventMouseButton:
		if event.device==InputEvent.DEVICE_ID_EMULATION:return false
		var point:=screen_coordinates(event.position)
		if event.pressed and point.x>=0 and event.button_index==MOUSE_BUTTON_LEFT:_mouse_owner=true
		if point.x<0 and not _mouse_owner:return false
		if not screen_on and event.pressed:set_screen(true);return true
		var copy:=event.duplicate() as InputEventMouseButton;copy.position=point;copy.global_position=point
		_mouse_enter_screen();screen_viewport.push_input(copy,true)
		if not event.pressed:_mouse_owner=false
		_last_touch[-1]=point
		return true
	if event is InputEventMouseMotion:
		if event.device==InputEvent.DEVICE_ID_EMULATION:return false
		var point:=screen_coordinates(event.position)
		if point.x<0:_mouse_leave_screen();return _mouse_owner
		var copy:=event.duplicate() as InputEventMouseMotion;copy.position=point;copy.global_position=point
		copy.relative=point-Vector2(_last_touch.get(-1,point));copy.screen_relative=copy.relative
		_last_touch[-1]=point
		_mouse_enter_screen();screen_viewport.push_input(copy,true)
		return true
	return false

func _drop_pointer_owners() -> void:
	_touch_owners.clear();_last_touch.clear();_mouse_owner=false;_primary_touch=-1
	_mouse_leave_screen()
	if is_instance_valid(ui) and is_instance_valid(ui._map):
		ui._map.cancel_gesture()

func _mouse_enter_screen() -> void:
	if not _screen_mouse_inside:
		screen_viewport.notify_mouse_entered()
		_screen_mouse_inside=true

func _mouse_leave_screen() -> void:
	if _screen_mouse_inside:
		screen_viewport.notify_mouse_exited()
		_screen_mouse_inside=false

func screen_coordinates(screen_point: Vector2) -> Vector2:
	if not is_instance_valid(focus_camera) or not model.visible:return Vector2(-1,-1)
	var origin:=model.to_local(focus_camera.project_ray_origin(screen_point))
	var direction:=model.global_basis.inverse()*focus_camera.project_ray_normal(screen_point)
	if absf(direction.z)<0.00001:return Vector2(-1,-1)
	var time:float=(0.0043-origin.z)/direction.z
	if time<0:return Vector2(-1,-1)
	var at:=origin+direction*time
	var uv:=Vector2(at.x/PhoneModel.SCREEN.x+0.5,0.5-at.y/PhoneModel.SCREEN.y)
	if uv.x<0 or uv.x>1 or uv.y<0 or uv.y>1:return Vector2(-1,-1)
	return uv*Vector2(SCREEN_SIZE)

func screen_to_global(at: Vector2) -> Vector3:
	var uv:=at/Vector2(SCREEN_SIZE)
	return model.to_global(Vector3((uv.x-0.5)*PhoneModel.SCREEN.x,(0.5-uv.y)*PhoneModel.SCREEN.y,0.0043))

func queue_save() -> void:
	_save_delay=0.35

func set_brightness(value: float, persist:=true) -> void:
	store.settings.brightness=clampf(value,0.2,1.0)
	_apply_brightness()
	if persist:queue_save()

func _apply_brightness() -> void:
	if screen_mesh==null:return
	var material:=screen_mesh.material_override as StandardMaterial3D
	material.albedo_color=Color.WHITE*float(store.settings.brightness) if screen_on else Color("04070b")
	material.albedo_texture=screen_viewport.get_texture() if screen_on else null

func power_percent() -> int:
	var now:=Time.get_ticks_msec()
	if now<_battery_refresh:return _battery_cache
	_battery_refresh=now+15000
	_battery_cache=-1
	# Read-only Android BatteryManager via Godot's built-in runtime bridge.
	# BATTERY_PROPERTY_CAPACITY=4; no location, account or battery_stats permission.
	if OS.get_name()=="Android" and Engine.has_singleton("AndroidRuntime"):
		var runtime:Object=Engine.get_singleton("AndroidRuntime")
		var context:Object=runtime.call("getApplicationContext")
		if context!=null:
			var manager:Object=context.call("getSystemService","batterymanager")
			if manager!=null:_battery_cache=int(manager.call("getIntProperty",4))
	if _battery_cache<0 or _battery_cache>100:_battery_cache=-1
	return _battery_cache

func battery_text() -> String:
	var percent:=power_percent()
	return "%d%%"%percent if percent>=0 else "—"

func conditions() -> Dictionary:
	return climate.conditions if climate!=null else Climate.sample(8.2)

func phone_location() -> String:
	if is_instance_valid(district_world):
		if is_instance_valid(district_world.panj) and district_world.panj.contains_position(player.global_position):
			return "Панҷ"
		if player.global_position.distance_to(district_world.arrival_marker())<850.:
			return "Ёзғанд"
		return "Ёзғанд – Панҷ"
	return "Соҳили Сарбанд"

func district_weather_text() -> String:
	if is_instance_valid(district_world):
		var rain: Variant = district_world.get("district_rain_amount")
		var wetness: Variant = district_world.get("district_pavement_wetness")
		if rain is float and rain > .025: return "Борони сабук"
		if wetness is float and wetness > .03: return "Роҳ намнок аст"
	return "Бе борон"

func world_time() -> String:
	# Fixed primary district time takes precedence over the service schedule.
	# Solo and archived visits retain their original fallback.
	if is_instance_valid(district_world):
		for key:StringName in [&"district_display_minute",&"room_civic_clock_minute",&"solo_market_clock_minute"]:
			if district_world.has_meta(key):
				var minute:=posmod(int(district_world.get_meta(key)),1440)
				return "%02d:%02d" % [floori(minute/60.0),posmod(minute,60)]
	return Climate.display_time(float(conditions().hour))

func format_time(hour: float) -> String:
	return Climate.display_time(hour)

func camera_texture() -> Texture2D:
	return camera_viewport.get_texture()

func aim_camera(delta: Vector2) -> void:
	_camera_yaw=wrapf(_camera_yaw-delta.x*0.004,-PI,PI)
	_camera_pitch=clampf(_camera_pitch-delta.y*0.004,-1.12,0.88)

func switch_lens() -> void:
	_cancel_photo_capture()
	if recording:stop_recording()
	selfie=not selfie

func set_camera_mode(mode: String) -> void:
	if mode not in ["portrait","photo","video"]:return
	if mode!=camera_mode:_cancel_photo_capture()
	if recording:stop_recording()
	camera_mode=mode
	# Portrait uses tighter optics; no false AI bokeh or segmentation claims.

func public_handset_pose()->int:
	if _background or not is_open:return PUBLIC_POCKET
	if call_to_ear:return PUBLIC_EAR
	if screen_on and is_instance_valid(ui) and ui.current_app=="camera":
		return PUBLIC_SHUTTER if Time.get_ticks_msec()<_public_shutter_until_ms else PUBLIC_AIM
	return PUBLIC_HAND

func shutter() -> void:
	if not _capture_allowed():return
	if camera_mode=="video":
		if recording:stop_recording()
		else:start_recording()
		return
	if _photo_pending:return
	# Describe the shutter press, not a claim that saving its image succeeded.
	_public_shutter_until_ms=Time.get_ticks_msec()+350
	_photo_generation+=1
	_photo_pending=true
	_capture_photo(_photo_generation)

func _cancel_photo_capture() -> void:
	_public_shutter_until_ms=-1
	# Each request owns its completion. An older suspended coroutine must not
	# consume a new shutter request after a quick lock, app switch or reopen.
	_photo_generation+=1
	_photo_pending=false

func _capture_allowed() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() and not _background and is_open and screen_on and is_instance_valid(ui) and ui.current_app=="camera"

func _photo_request_active(generation: int) -> bool:
	return _photo_pending and generation==_photo_generation and _capture_allowed()

func _capture_photo(generation: int) -> void:
	if DisplayServer.get_name()=="headless":_photo_pending=false;_notify("Аксгирӣ муҳити рендерро талаб мекунад.");return
	camera_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	await RenderingServer.frame_post_draw
	if not _photo_request_active(generation):return
	await RenderingServer.frame_post_draw
	if not _photo_request_active(generation):return
	var image:=camera_viewport.get_texture().get_image()
	store.location_title=phone_location()
	var result:Dictionary=store.save_photo(image,world_time(),player.global_position)
	_photo_pending=false
	_notify("Акс дар Галерея нигоҳ дошта шуд." if result.error==OK else "Ҷой намонд ё акс нигоҳ дошта нашуд.")
	_update_viewports()

func start_recording() -> void:
	if not _capture_allowed():return
	if DisplayServer.get_name()=="headless":_notify("Сабти видео муҳити рендерро талаб мекунад.");return
	if not store.can_save(PhoneVideo.MAX_BYTES):_notify("Галерея пур аст. Файлҳои нолозимро ҳазф кунед.");return
	_video=PhoneVideo.new();recording=true;record_seconds=0;_record_interval=0
	_record_started_usec=Time.get_ticks_usec();_record_last_usec=_record_started_usec
	ui.recording_changed()

func _capture_video_frame(duration: float) -> void:
	if not recording or _capture_busy or not _capture_allowed():return
	_capture_busy=true
	var recorder:RefCounted=_video
	await RenderingServer.frame_post_draw
	if recording and recorder==_video and _capture_allowed():
		var image:=camera_viewport.get_texture().get_image()
		if not recorder.append_frame(image,duration):stop_recording()
	_capture_busy=false

func stop_recording() -> void:
	if not recording:return
	recording=false
	var path:=store.new_path("avi")
	var error:Error=_video.save(path)
	if error==OK:
		store.location_title=phone_location()
		var result:Dictionary=store.register_media(path,"video",world_time(),player.global_position,{"duration":_video.elapsed,"fps":_video.frame_rate,"frames":_video.frames.size(),"audio":false})
		error=result.error
	_notify("Видео дар Галерея нигоҳ дошта шуд (бе садо)." if error==OK else "Навор нигоҳ дошта нашуд.")
	ui.recording_changed()
	_video=null

func media_thumbnail(item: Dictionary, full:=false) -> Texture2D:
	var path:=store.media_path(item)
	var key:=path+("#full" if full else "#thumb")
	if _thumbnail_cache.has(key):return _thumbnail_cache[key]
	var image:Image
	if item.type=="video":
		var video:=PhoneVideo.new()
		if video.open(path)==OK:image=video.frame(0)
	else:image=Image.load_from_file(path)
	if image==null or image.is_empty():return null
	if not full:
		var factor:=176.0/maxi(image.get_height(),image.get_width())
		image.resize(maxi(1,roundi(image.get_width()*factor)),maxi(1,roundi(image.get_height()*factor)),Image.INTERPOLATE_BILINEAR)
	var texture:=ImageTexture.create_from_image(image)
	if _thumbnail_cache.size()>=20:_thumbnail_cache.erase(_thumbnail_cache.keys()[0])
	_thumbnail_cache[key]=texture
	return texture

func gallery_toggle(item: Dictionary) -> void:
	var path:=store.media_path(item)
	if _playing_file==path and _playing_video!=null:
		if not _playing and _play_position*_playing_video.frame_rate>=_playing_video.frame_count():_play_position=0
		_playing=not _playing
		return
	_playing_video=PhoneVideo.new()
	if _playing_video.open(path)!=OK:_notify("Навор хонда нашуд.");_playing_video=null;return
	_playing_file=path;_play_position=0;_last_video_frame=-1;_playing=true

func gallery_stop() -> void:
	_playing=false;_playing_video=null;_playing_file="";_play_position=0;_gallery_texture=null

func gallery_is_playing() -> bool:return _playing
func gallery_texture() -> Texture2D:return _gallery_texture
func gallery_seconds() -> float:return _play_position

func set_volume(value: float, persist:=true) -> void:
	store.settings.volume=clampf(value,0,1)
	if music!=null:music.volume_db=linear_to_db(maxf(value*0.45,0.0001))
	if persist:queue_save()

func toggle_music() -> void:
	if _background:return
	if music.stream==null:music_select(_track);return
	# Godot reports playing=false while paused. Keep the existing native
	# playback/position instead of starting the song again on explicit resume.
	if music.has_stream_playback():music.stream_paused=not music.stream_paused
	else:music.stream_paused=false;music.play()

func music_select(index: int) -> void:
	# A native finished callback already queued at focus loss must not start a
	# new song in the background. Foreground playback stays an explicit action.
	if _background:return
	_track=posmod(index,music_tracks.size())
	var path:String=music_tracks[_track].file
	if not ResourceLoader.exists(path):_notify("Оҳанг дастрас нест.");return
	music.stream_paused=false;music.stop()
	music.stream=load(path)
	music.stream_paused=false;music.play()
	if soundscape!=null and soundscape.get("music")!=null:soundscape.music.stop()

func music_next(direction: int) -> void:music_select(_track+direction)
func music_playing() -> bool:return music!=null and music.playing and not music.stream_paused
func music_title() -> String:return str(music_tracks[_track].title)
func music_position() -> float:return music.get_playback_position() if music!=null else 0.0
func music_length() -> float:return music.stream.get_length() if music!=null and music.stream!=null else 0.0

func toggle_flashlight() -> void:
	flashlight_enabled=not flashlight_enabled
	flashlight.visible=flashlight_enabled and is_open
	_notify("Чароғ равшан шуд." if flashlight_enabled else "Чароғ хомӯш шуд.")

func map_points() -> Array[Dictionary]:
	var points:Array[Dictionary]=[{"id":"beach","name":"Соҳил","position":Vector3(0,0,3)}]
	var titles: Array[String]=["Чинор","Насим","Садаф"]
	for i in 3:points.append({"id":"lodge%d"%i,"name":titles[i],"position":Vector3(-15+i*10,1.62,21)})
	var unlabelled := 0
	for vehicle in get_tree().get_nodes_in_group("orom_vehicle"):
		if not vehicle is Node3D:continue
		var identity := str(vehicle.get_meta("vehicle_id",""))
		var map_id := "vehicle" if identity=="beach" or (identity.is_empty() and unlabelled==0) else ("vehicle:"+identity if not identity.is_empty() else "vehicle:unlabelled%d"%unlabelled)
		if identity.is_empty():unlabelled+=1
		points.append({"id":map_id,"name":str(vehicle.get_meta("map_name","Мошин")),"position":vehicle.global_position})
	for provider in get_tree().get_nodes_in_group("orom_map_provider"):
		if provider.has_method("map_points"):points.append_array(provider.call("map_points"))
	for peer in contacts():
		if peer.get("sharing_location",false) and peer.get("location",null) is Vector3:
			points.append({"id":"peer%d"%int(peer.peer_id),"name":str(peer.name),"position":peer.location})
	points.append_array(_extra_shared_points)
	return points

func _notify(message: String) -> void:
	if ui!=null:ui.notify(message)
	notification_requested.emit(message)

func set_lan(service: Node) -> void:
	lan=service
	if lan==null:return
	lan.peers_changed.connect(func():ui.network_changed())
	lan.status_changed.connect(func(_state:String,_detail:String):ui.network_changed())
	lan.chat_received.connect(func(message:Dictionary):
		ui.network_changed();_notify("Паёми нав · "+str(message.get("sender_name","Дӯст"))))
	lan.call_changed.connect(_call_changed)

func is_district() -> bool:
	return is_instance_valid(district_world)

func connected() -> bool:
	if is_district():return is_instance_valid(district_voice) and district_voice.phone_ready()
	return is_instance_valid(lan) and str(lan.state) in ["hosting","connected"]

func district_host_address() -> String:
	if not is_district() or not is_instance_valid(district_voice) or district_voice.role != "host":
		return ""
	return str(district_voice.local_address_text())

func district_room_size() -> int:
	return int(district_voice.room_player_count()) if is_district() and is_instance_valid(district_voice) and district_voice.has_method("room_player_count") else 0

func district_ping() -> int:
	return int(district_voice.phone_ping_ms()) if is_district() and connected() else -1

func district_muted() -> bool:
	return is_district() and connected() and district_voice.call_muted

func toggle_district_mute() -> void:
	if is_district() and connected() and call_state()=="active":
		district_voice.call_set_muted(not district_voice.call_muted)

func set_district_voice_status(text:String) -> void:
	district_voice_status=text
	if is_instance_valid(ui):ui.network_changed.call_deferred()
func sharing_location() -> bool:return lan!=null and bool(lan.sharing_location)
func contacts() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if is_district():
		if connected():result.append({"peer_id":1,"name":"Дӯсти бозӣ","sharing_location":false})
	elif lan!=null:result.assign(lan.list_contacts())
	return result
func conversation(peer_id:int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if lan!=null:result.assign(lan.conversation(peer_id))
	return result
func call_state() -> String:
	if is_district():return str(district_voice.call_state) if connected() else "idle"
	return str(lan.call_state) if lan!=null else "idle"
func call_peer_id() -> int:
	if is_district():return 1 if connected() and call_state()!="idle" else 0
	return int(lan.call_peer) if lan!=null else 0

func peer_name(peer_id: int) -> String:
	for peer in contacts():
		if int(peer.peer_id)==peer_id:return str(peer.name)
	return "Дӯсти LAN"

func lan_status_text() -> String:
	if lan==null:return "Пайвасти LAN дастрас нест."
	var states:Dictionary={"offline":"Офлайн","hosting":"Ҷаҳон кушода аст","connecting":"Пайвастшавӣ…","connected":"Пайваст шуд","error":"Хатои пайвастшавӣ"}
	var text:String=states.get(str(lan.state),str(lan.state))
	if str(lan.state)=="hosting":text+="\n"+", ".join(lan.local_addresses())
	return text

func host_lan() -> void:
	if lan==null:_notify("LAN дастрас нест.");return
	var result:Error=lan.host(str(store.settings.display_name))
	_notify("Ҷаҳон барои дӯстон кушода шуд." if result==OK else (str(lan.detail) if not str(lan.detail).is_empty() else "Кушодани ҷаҳон муяссар нашуд."))

func join_lan(address: String) -> void:
	if lan==null:_notify("LAN дастрас нест.");return
	var result:Error=lan.join(address.strip_edges(),str(store.settings.display_name))
	_notify("Кӯшиши пайвастшавӣ…" if result==OK else (str(lan.detail) if not str(lan.detail).is_empty() else "IP ё пайвастшавиро санҷед."))

func leave_lan() -> void:
	if lan!=null:lan.leave()

func toggle_location_sharing() -> void:
	if lan==null:_notify("Аввал ба LAN пайваст шавед.");return
	var desired:bool=not lan.sharing_location
	lan.set_location_sharing(desired)
	_notify("Мубодилаи ҷойи бозӣ дархост шуд." if desired else "Хомӯш кардани мубодила дархост шуд.")

func send_message(peer_id: int, message: String) -> Error:
	if lan==null:return ERR_UNAVAILABLE
	var result:Error=lan.send_message(peer_id,message.strip_edges())
	if result!=OK:_notify("Паём фиристода нашуд. Пайвастро санҷед.")
	return result

func share_location(peer_id: int) -> void:
	if lan==null:return
	var result:Error=lan.share_location(peer_id)
	_notify("Ҷойи ҳозираи бозӣ фиристода шуд." if result==OK else "Ҷойгиршавӣ фиристода нашуд.")

func view_shared_location(location: Variant) -> void:
	var at:=Vector3.ZERO
	if location is Vector3:at=location
	elif location is Array and location.size()==3:at=Vector3(float(location[0]),float(location[1]),float(location[2]))
	else:return
	_extra_shared_points=[{"id":"shared","name":"Ҷойи фиристодашуда","position":at}]
	_pending_map_focus=at

func take_map_focus() -> Variant:
	var at:Variant=_pending_map_focus
	_pending_map_focus=null
	return at

func call_peer(peer_id: int) -> void:
	if is_district():
		if peer_id==1 and connected():
			if not district_voice.dial():_notify("Занг оғоз нашуд.")
		return
	if lan==null:return
	var result:Error=lan.request_call(peer_id)
	if result!=OK:_notify("Занги овозӣ дастрас нест.")
	else:lan.set_microphone_enabled(true)

func accept_call() -> void:
	if is_district():
		if connected() and is_open and focus_mode and screen_on and not _background and not call_to_ear:
			district_voice.call_answer(true)
		return
	if lan!=null:lan.accept_call();lan.set_microphone_enabled(true)

func end_call() -> void:
	if is_district():
		if connected():
			if call_state()=="incoming":district_voice.call_answer(false)
			else:district_voice.call_hangup()
		return
	if lan==null:return
	if lan.call_state=="incoming":lan.reject_call()
	else:lan.end_call()

func _call_changed(state: String, peer_id: int) -> void:
	store.log_call(peer_name(peer_id),state,peer_id)
	if state=="incoming":
		_notify("Занги воридотӣ · "+peer_name(peer_id))
	elif state=="unavailable":_notify("Микрофон ё пайвасти овоз дастрас нест.")
	ui.network_changed()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_application_paused=true
		NOTIFICATION_APPLICATION_FOCUS_OUT:_application_focused=false
		NOTIFICATION_APPLICATION_RESUMED:_application_paused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true
		_:return
	# Pause and focus are independent OS blockers. Releasing one cannot wake
	# either viewport or the phone service loop while the other remains active.
	var blocked:bool=_application_paused or not _application_focused
	if blocked==_background:return
	_background=blocked
	if blocked:
		_cancel_photo_capture()
		if recording:stop_recording()
		if music!=null and music.playing:music.stream_paused=true
		if store!=null and is_instance_valid(ui):store.save()
		_drop_pointer_owners()
	_update_viewports()

func diagnostics() -> Dictionary:
	return {"open":is_open,"focus":focus_mode,"screen":screen_on,"app":ui.current_app if ui!=null else "", "media_count":store.media.size(),"media_bytes":store.storage_bytes(),"recording":recording,"camera_rendering":camera_viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED if camera_viewport!=null else false,"screen_rendering":screen_viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED if screen_viewport!=null else false,"external_services":false,"media_is_actual_render":true}

func _exit_tree() -> void:
	_cancel_photo_capture()
	if is_instance_valid(music):
		music.stream_paused=false
		music.stop()
		music.stream=null
