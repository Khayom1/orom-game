extends "res://game/touch_controls.gd"
## Old optional visits remain isolated; the primary district has its own handset.
const PROP_NAME_TJ := "Макаров"
const MARKET_CONTEXT := &"district_market_docket"
var has_handset:=false
var recovery_available:=false

func set_recovery_available(value:bool)->void:
	if recovery_available==value:return
	recovery_available=value
	queue_redraw()

var solo_handbrake_enabled:=false
# The mounted fleet, not touch input, decides whether a requested shift is safe.
const RANGE_ACTIONS:Array[StringName]=[&"range_p",&"range_d",&"range_n",&"range_r"]
const RANGE_VALUES:Array[int]=[0,1,2,-1]
const RANGE_LABELS:Array[String]=["P","D","N","R"]
var range_selector_active:=false
var selected_range:=0 # 0 Park, 1 Drive, 2 Neutral, -1 Reverse.
var range_popup_open:=false
var engine_requested:=true
var engine_live:=false
var beam_mode:=0

func show_drive_range(r:int)->void:
	selected_range=r
	reverse_selected=r<0
	range_popup_open=false
	queue_redraw()

func show_ignition(on:bool)->void:
	if engine_requested==on:return
	engine_requested=on
	if not on:engine_live=false
	queue_redraw()

func show_engine_running(on:bool)->void:
	if engine_live==on:return
	engine_live=on
	queue_redraw()

func show_beam_mode(mode:int)->void:
	var value:=clampi(mode,0,2)
	if beam_mode==value:return
	beam_mode=value
	queue_redraw()

func driver_icon_ink(on:bool)->Color:
	return Color.WHITE if on else Color("#151819")

func _driver_selector_visible()->bool:
	return range_selector_active and enabled and hud_visible and vehicle_mode and driver_controls and not menu_open and not phone_focus

func _range_popup_rect()->Rect2:
	var k:=control_scale()
	var origin:=Vector2(viewport_size().x-205.*k,viewport_size().y-225.*k)
	return Rect2(origin-Vector2(42.,45.+192.)*k,Vector2(84.,192.)*k)

func drive_input()->Vector3:
	var v:=super.drive_input()
	if range_selector_active:
		if selected_range==0:v.x=0.0
		elif selected_range==-1:v.x=-absf(v.x)
		else:v.x=maxf(0.0,v.x)
	return v
var solo_crouch_enabled:=false
var _crouch_wet:=false
var _crouch_low:=false
var _crouch_stand_blocked:=false
var prop_available:=false
var prop_equipped:=false
var punch_available:=false
var prop_ready:=false
var prop_charges:=0
var prop_reloading:=false
var prop_aimed:=false
var _prop_taps:Dictionary={}
var _market_touch_owner:=-1
var _market_touch_label:=""
var opening_target_token := -1
var _opening_taps:Dictionary={}
var _context_press_kind:=&""
var _context_press_identity := ""

func set_prop_hud(available:bool,equipped:bool,ready:bool,count:int,reloading:bool,aimed:bool,can_punch:bool=false)->void:
	if prop_available==available and prop_equipped==equipped and prop_ready==ready and prop_charges==count and prop_reloading==reloading and prop_aimed==aimed and punch_available==can_punch:return
	punch_available=can_punch
	prop_available=available;prop_equipped=equipped;prop_ready=ready;prop_charges=count;prop_reloading=reloading;prop_aimed=aimed
	queue_redraw()

func action_centers() -> Dictionary:
	var shown := super.action_centers()
	shown.erase(&"settings")
	if not has_handset:shown.erase(&"phone")
	if recovery_available and enabled and hud_visible and not menu_open and not phone_focus and not vehicle_mode:
		shown[&"recovery_drop"]=Vector2(viewport_size().x*.5,56.*control_scale())
	if _offers_crouch_walk():
		var screen:=viewport_size()
		var k:=control_scale()
		shown[&"crouch_walk"]=Vector2(screen.x-205.0*k,screen.y-325.0*k)
	if _offers_handbrake() and not range_popup_open:
		var screen:=viewport_size()
		var f:=control_scale()
		shown[&"handbrake"]=Vector2(screen.x-205.0*f,screen.y-325.0*f)
	if _driver_selector_visible():
		var screen:=viewport_size()
		var k:=control_scale()
		shown[&"engine_power"]=Vector2(screen.x-98.*k,screen.y-325.*k)
		if range_popup_open:
			var popup:=_range_popup_rect()
			for i in 4:
				shown[RANGE_ACTIONS[i]]=popup.position+Vector2(popup.size.x*.5,(i+.5)*popup.size.y/4.)
	if prop_available and not menu_open and not vehicle_mode and not phone_focus and hud_visible:
		var f:=control_scale()
		var screen:=viewport_size()
		shown[&"prop_icon"]=Vector2(screen.x-41.0*f,56.0*f)
		if punch_available:
			shown[&"solo_punch"]=Vector2(screen.x-202.0*f,screen.y-94.0*f)
		if prop_ready:
			shown[&"prop_use"]=Vector2(screen.x-202.0*f,screen.y-94.0*f)
			shown[&"prop_aim"]=Vector2(screen.x-303.0*f,screen.y-94.0*f)
			shown[&"prop_refill"]=Vector2(screen.x-47.0*f,122.0*f)
	if _swim_depth_mode>0 and swimming_mode and enabled and hud_visible and not menu_open and not vehicle_mode and not phone_focus:
		var f:=control_scale()
		var s:=viewport_size()
		shown[&"swim_depth"]=Vector2(s.x-98.*f,s.y-100.*f) # The usual jump slot.
	return shown

func _action_chrome(action:StringName)->bool:
	return action!=&"prop_refill" and action not in RANGE_ACTIONS # Compact selector paints its own rows.

func _action_at(at:Vector2)->StringName:
	if _driver_selector_visible() and range_popup_open:
		var panel:=_range_popup_rect()
		if panel.has_point(at):
			return RANGE_ACTIONS[clampi(int((at.y-panel.position.y)/panel.size.y*4.),0,3)]
		var selector:Vector2=action_centers()[&"reverse"]
		if at.distance_to(selector)<=45.*control_scale():return &"reverse"
		return &"close_range_popup"
	var hit:=super._action_at(at)
	if hit==&"prop_refill":
		var f:=control_scale()
		var center:Vector2=action_centers()[hit]
		if not Rect2(center-Vector2(37,17)*f,Vector2(74,34)*f).has_point(at):return &""
	return hit

func _review_market_touch(event: InputEvent) -> void:
	# Do not leave a payment armed after a drag off the hand or an up outside
	# it. Non-market touch, movement, camera and desktop key routing stay in
	# the parent implementation.
	if _market_touch_owner>=0:
		if event is InputEventScreenDrag and event.index==_market_touch_owner and _action_at(event.position)!=&"context":
			_clear_market_touch()
		elif event is InputEventScreenTouch and event.index==_market_touch_owner and not event.pressed and _action_at(event.position)!=&"context":
			_clear_market_touch()

func _clear_market_touch()->void:
	_market_touch_owner=-1
	_market_touch_label=""
	_context_press_kind=&""
	_context_press_identity=""

func _context_identity(kind:StringName)->String:
	if kind==MARKET_CONTEXT:return "" # Existing docket identifies the operation by its caption.
	if kind==&"district_vehicle_enter":return str(get_meta("qualified_vehicle_identity",""))
	return str(get_meta("qualified_context_identity",""))

func _qualified_context(kind:StringName,label_text:String,identity:String)->bool:
	match kind:
		&"district_vehicle_enter":
			var vehicle:=identity.split(":")
			return not label_text.is_empty() and vehicle.size()==3 and vehicle[0]=="vehicle" and vehicle[1].is_valid_int() and vehicle[1].to_int()>0 and vehicle[2].is_valid_int() and vehicle[2].to_int() in [0,1,2,3]
		&"district_people_talk":return not label_text.is_empty() and identity.begins_with("person:") and identity.length()>7
		&"talk":return not label_text.is_empty() and identity.begins_with("room-person:") and identity.length()>12
		&"solo_shared_taxi_board":
			var parts:=identity.split(":")
			if parts.size() not in [2,4] or parts[0]!="taxi" or not parts[1].is_valid_int() or parts[1].to_int()<=0:return false
			return parts.size()==2 or (parts[2].is_valid_int() and parts[2].to_int() in [0,1,2,3] and parts[3] in ["-1","1"])
		MARKET_CONTEXT:return not label_text.is_empty()
	return false

func _begin_action(action: StringName, owner: int) -> void:
	if action==&"context" and context_action in [MARKET_CONTEXT,&"talk",&"district_people_talk",&"solo_shared_taxi_board",&"district_vehicle_enter"] and owner>=0:
		# Capture the shown action, never transact on Android finger-down.
		var identity:=_context_identity(context_action)
		if _market_touch_owner<0 and _qualified_context(context_action,context_label,identity):
			_context_press_identity=identity
			_market_touch_owner=owner
			_market_touch_label=context_label
			_context_press_kind=context_action
		return
	# The parent input router already owns this finger until up/cancel.
	# A hold is sampled by the chassis; it is not a toggle or an action event.
	if action==&"handbrake":
		return
	# A tap must end on its own icon. An incoming drag or Android cancellation
	# cannot accidentally equip/use it. No keyboard/global automatic equip.
	if action==&"context" and context_action==&"district_opening" and owner!=-3:
		_opening_taps[owner]=opening_target_token
		_prop_taps[owner]=&"context"
		return
	if action==&"close_range_popup":
		range_popup_open=false
		queue_redraw()
		return
	if action in [&"recovery_drop",&"solo_punch",&"prop_icon",&"prop_use",&"prop_aim",&"prop_refill",&"swim_depth",&"crouch_walk",&"engine_power"] or action in RANGE_ACTIONS or (action==&"reverse" and range_selector_active):
		_prop_taps[owner]=action
		return
	# A district door selects its seat with a single ordinary tap.
	# The separately archived coastline retains its hold-to-open menu.
	if action == &"context" and context_action in [&"vehicle_enter",&"district_vehicle_enter"]:
		_activate(action)
		return
	super._begin_action(action, owner)

func _release_finger(index:int,canceled:bool=false)->void:
	var market_tap:=index>=0 and index==_market_touch_owner
	var market_label:=_market_touch_label
	var captured_kind:=_context_press_kind
	var captured_identity:=_context_press_identity
	if market_tap:_clear_market_touch()
	var action:StringName=_prop_taps.get(index,&"")
	_prop_taps.erase(index)
	var target:int=_opening_taps.get(index,-1)
	_opening_taps.erase(index)
	super._release_finger(index,canceled)
	if market_tap and not canceled and enabled and hud_visible and not menu_open and not vehicle_mode and not phone_focus and not _app_paused and _app_focused:
		if context_action==captured_kind and context_label==market_label and _context_identity(context_action)==captured_identity and _qualified_context(captured_kind,market_label,captured_identity):_activate(&"context")
	if action==&"context" and (context_action!=&"district_opening" or target<0 or target!=opening_target_token):return
	if not canceled and not action.is_empty() and enabled and hud_visible and not menu_open and action_centers().has(action):
		_activate(action)

func reset_input()->void:
	_clear_market_touch()
	_prop_taps.clear()
	_opening_taps.clear()
	range_popup_open=false
	super.reset_input()

func set_solo_crouch_hud(wet:bool,low:bool,blocked:bool)->void:
	if wet==_crouch_wet and low==_crouch_low and blocked==_crouch_stand_blocked:return
	_crouch_wet=wet;_crouch_low=low;_crouch_stand_blocked=blocked
	queue_redraw()

func _offers_crouch_walk()->bool:
	return solo_crouch_enabled and enabled and hud_visible and not menu_open and not vehicle_mode and not phone_focus and not swimming_mode and not _crouch_wet

func _offers_handbrake()->bool:
	return solo_handbrake_enabled and enabled and hud_visible and vehicle_mode and driver_controls and not menu_open and not phone_focus

func rear_brake_input()->float:
	if not _offers_handbrake() or _app_paused or not _app_focused:return 0.0
	return float(&"handbrake" in action_fingers.values() or keyboard_keys.get(KEY_B,false))

func _in_move_region(at: Vector2) -> bool:
	return not (vehicle_mode and not driver_controls) and super._in_move_region(at)

func _activate(action: StringName) -> void:
	if vehicle_mode and not driver_controls and action in [&"accelerate",&"brake",&"reverse",&"horn",&"lights"]:
		return
	if range_selector_active and (action==&"reverse" or action==&"engine_power" or action in RANGE_ACTIONS):
		if _driver_selector_visible():
			if action==&"reverse":
				range_popup_open=not range_popup_open
				queue_redraw()
			elif action==&"engine_power" or range_popup_open:
				range_popup_open=false
				queue_redraw()
				action_requested.emit(action)
		return
	# Space continues to be the desktop equivalent of this slot. Never emit
	# a jump while deep; a swipe/cancel on the touch slot does not toggle.
	if swimming_mode and action==&"jump":
		if action_centers().has(&"swim_depth"):super._activate(&"swim_depth")
		return
	super._activate(action)

func _draw_icon(action: StringName, c: Vector2, s: float, ink: Color) -> void:
	if action==&"recovery_drop":
		# Two opposing curved arrows (🔄), drawn as vectors for all Android
		# fonts and densities. The icon contains no lettering.
		draw_arc(c,14.*s,-PI,-.15,24,ink,2.6*s,true)
		draw_arc(c,14.*s,0.,PI-.15,24,ink,2.6*s,true)
		_path(c,s,ink,[Vector2(8,-7),Vector2(14,0),Vector2(20,-7)])
		_path(c,s,ink,[Vector2(-8,7),Vector2(-14,0),Vector2(-20,7)])
		return
	if action==&"reverse" and range_selector_active:
		var letter:String=RANGE_LABELS[RANGE_VALUES.find(selected_range)]
		draw_string(ThemeDB.fallback_font,c+Vector2(-18,8)*s,letter,HORIZONTAL_ALIGNMENT_CENTER,36*s,maxi(13,roundi(23*s)),ink)
		return
	if action==&"engine_power":
		var tint:=driver_icon_ink(engine_live)
		# A quiet hairline keeps the dark OFF glyph readable on dark trim;
		# the glyph itself remains black. White only when the engine runs.
		if not engine_live:
			draw_arc(c,13.*s,-PI/2.+.50,PI*1.5-.50,28,Color("#9ca5a57a"),3.8*s,true)
			draw_line(c+Vector2(0,-17)*s,c+Vector2(0,-2)*s,Color("#9ca5a57a"),3.8*s,true)
		draw_arc(c,13.*s,-PI/2.+.50,PI*1.5-.50,28,tint,2.4*s,true)
		draw_line(c+Vector2(0,-17)*s,c+Vector2(0,-2)*s,tint,2.5*s,true)
		return
	if action==&"lights" and range_selector_active:
		var tint:=driver_icon_ink(beam_mode>0)
		var optic:=c+Vector2(-3.,0.)*s
		if beam_mode==0:
			draw_arc(optic,12.*s,PI/2.,PI*1.5,24,Color("#9ca5a57a"),3.6*s,true)
			draw_line(optic+Vector2(0.,-12.)*s,optic+Vector2(0.,12.)*s,Color("#9ca5a57a"),3.6*s,true)
		draw_arc(optic,12.*s,PI/2.,PI*1.5,24,tint,2.2*s,true)
		draw_line(optic+Vector2(0.,-12.)*s,optic+Vector2(0.,12.)*s,tint,2.2*s,true)
		if beam_mode>0:
			for y:float in [-9.,-1.,7.]:
				# Low beam: downward-sloping rays. High: straight rays.
				draw_line(c+Vector2(2.,y)*s,c+Vector2(17.,y+(5. if beam_mode==1 else 0.))*s,tint,2.2*s,true)
		return
	if action==&"crouch_walk":
		var tint:=Color("#ffd48b") if _crouch_stand_blocked else (Color("#b4ffcc") if _crouch_low else ink)
		draw_circle(c+Vector2(4,-12)*s,3.4*s,tint,true)
		_path(c,s,tint,[Vector2(2,-7),Vector2(-7,1),Vector2(3,5),Vector2(-1,13),Vector2(7,13)])
		_path(c,s,tint,[Vector2(-4,-2),Vector2(6,0),Vector2(11,4)])
		_path(c,s,tint,[Vector2(-7,1),Vector2(-12,10),Vector2(-17,10)])
		return
	if action==&"swim_depth":
		var y:float=-1. if _swim_depth_mode==1 else 1.
		_path(c,s,ink,[Vector2(-9.,y*1.),Vector2(0.,-y*8.),Vector2(9.,y*1.)])
		draw_line(c+Vector2(0.,y*1.)*s,c+Vector2(0.,-y*8.)*s,ink,2.2*s,true)
		for x:float in [-11.,-2.,7.]:
			_path(c,s,ink,[Vector2(x,10.),Vector2(x+3.,8.),Vector2(x+6.,10.)])
		if _swim_depth_mode==2 and _swim_air_fraction<.999:
			draw_arc(c,29.*s,-PI/2.,-PI/2.+TAU*_swim_air_fraction,24,ink,2.*s,true)
		return
	match action:
		&"handbrake":
			var shade:=Color("#b4ffcc") if rear_brake_input()>0.0 else ink
			draw_arc(c,11*s,0,TAU,26,shade,2*s,true)
			draw_arc(c,16*s,-.63,.63,10,shade,1.9*s,true)
			draw_arc(c,16*s,PI-.63,PI+.63,10,shade,1.9*s,true)
			_path(c,s,shade,[Vector2(-2,6),Vector2(-2,-5),Vector2(3,-5),Vector2(5,-3),Vector2(5,0),Vector2(3,2),Vector2(-2,2)])
			return
		&"solo_punch":
			_path(c,s,ink,[Vector2(-11,3),Vector2(-14,-1),Vector2(-12,-6),Vector2(-9,-6),Vector2(-9,-10),Vector2(-4,-11),Vector2(-1,-9),Vector2(2,-12),Vector2(6,-10),Vector2(8,-8),Vector2(11,-8),Vector2(14,-4),Vector2(13,3),Vector2(8,9),Vector2(7,13),Vector2(-7,13),Vector2(-8,8),Vector2(-11,3)])
			return
		&"prop_icon":
			_path(c,s,ink,[Vector2(-16,-9),Vector2(13,-9),Vector2(16,-5),Vector2(14,0),Vector2(-1,0),Vector2(-4,12),Vector2(-12,11),Vector2(-9,0),Vector2(-16,0),Vector2(-16,-9)])
			return
		&"prop_use":
			draw_arc(c,11*s,0,TAU,24,ink,2*s,true)
			draw_circle(c,3*s,ink)
			return
		&"prop_aim":
			for direction in [Vector2.UP,Vector2.LEFT,Vector2.DOWN,Vector2.RIGHT]:
				draw_line(c+direction*6*s,c+direction*15*s,ink,2*s,true)
			draw_circle(c,2*s,Color("#ffe4a5") if prop_aimed else ink)
			return
	if action==&"context" and context_action==&"district_opening":
		if context_icon=="window_opening":
			_path(c,s,ink,[Vector2(-13,-11),Vector2(13,-11),Vector2(13,11),Vector2(-13,11),Vector2(-13,-11)])
			draw_line(c+Vector2(0,-10)*s,c+Vector2(0,10)*s,ink,2*s,true)
			draw_line(c+Vector2(-12,0)*s,c+Vector2(12,0)*s,ink,2*s,true)
		else:
			_path(c,s,ink,[Vector2(-12,12),Vector2(-12,-13),Vector2(12,-13),Vector2(12,12)])
			_path(c,s,ink,[Vector2(-12,-12),Vector2(3,-8),Vector2(3,15),Vector2(-12,12)])
			draw_circle(c+Vector2(-1,3)*s,1.8*s,ink)
		return
	if action==&"context" and context_icon=="vehicle_door":
		var body:=PackedVector2Array([c+Vector2(-14,13)*s,c+Vector2(-14,-4)*s,c+Vector2(-7,-14)*s,c+Vector2(9,-14)*s,c+Vector2(15,-4)*s,c+Vector2(15,13)*s,c+Vector2(-14,13)*s])
		draw_polyline(body,ink,2.2*s,true)
		draw_line(c+Vector2(-13,-4)*s,c+Vector2(14,-4)*s,ink,2.*s,true)
		draw_line(c+Vector2(4,2)*s,c+Vector2(10,2)*s,ink,2.*s,true)
		return
	super._draw_icon(action,c,s,ink)

var menu_open := false

func _input(event: InputEvent) -> void:
	if not _driver_selector_visible() and range_popup_open:
		range_popup_open=false
		queue_redraw()
	if menu_open:
		_clear_market_touch()
		return
	_review_market_touch(event)
	if event is InputEventKey:
		var key:=event as InputEventKey
		var code:=key.physical_keycode if key.physical_keycode else key.keycode
		if code==KEY_CTRL and _offers_crouch_walk() and not _app_paused and _app_focused:
			if key.pressed and not key.echo:_activate(&"crouch_walk")
			get_viewport().set_input_as_handled()
			return
	if not _prop_taps.is_empty():
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			if _prop_taps.has(event.index) and _action_at(event.position)!=_prop_taps[event.index]:_prop_taps.erase(event.index)
		elif event is InputEventMouseButton or event is InputEventMouseMotion:
			if event.device!=InputEvent.DEVICE_ID_EMULATION and _prop_taps.has(-2) and _action_at(event.position)!=_prop_taps[-2]:_prop_taps.erase(-2)
	super._input(event)

func _prop_name_layout() -> Dictionary:
	if not enabled or not hud_visible or not prop_available or not prop_equipped or menu_open or vehicle_mode or phone_focus:
		return {}
	var screen := viewport_size()
	var k := control_scale()
	var label_edge := screen.x - 93.0*k # left of the existing charge hit rectangle
	var font := ThemeDB.fallback_font
	var px := maxi(12,roundi(15*k))
	var width := font.get_string_size(PROP_NAME_TJ,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var ascent := font.get_ascent(px)
	var descent := font.get_descent(px)
	var baseline := 112.0*k+(ascent-descent)*.5 # below camera / phone tap circles
	var pos := Vector2(label_edge-width,baseline)
	if pos.x < 6.0 or baseline-ascent < 4.0 or baseline+descent > screen.y-4.0:
		return {}
	return {"text":PROP_NAME_TJ,"at":pos,"px":px,"ink":Rect2(pos-Vector2(2.,ascent+2.),Vector2(width+4.,ascent+descent+4.))}

# The market reuses the hand action. Paint its actual intent one or two lines
# above that same hitbox; never allocate another touch target or modal.
func _market_context_layout() -> Dictionary:
	if not enabled or not hud_visible or menu_open or vehicle_mode or phone_focus or context_action!=MARKET_CONTEXT or context_label.is_empty():
		return {}
	var centers:=action_centers()
	if not centers.has(&"context"):return {}
	var at:Vector2=centers[&"context"]
	var k:=control_scale()
	var right:=minf(viewport_size().x-4.,at.x+50.*k)
	var width:=floori(minf(204.*k,right-4.))
	if width<24:return {}
	var font:=get_theme_default_font()
	var px:=maxi(12,roundi(16.*k))
	var lines:=PackedStringArray()
	var current:=""
	for word:String in context_label.split(" ",false):
		var joined:=word if current.is_empty() else current+" "+word
		if not current.is_empty() and font.get_string_size(joined,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:
			lines.append(current);current=word
		else:current=joined
	if not current.is_empty():lines.append(current)
	if lines.is_empty() or lines.size()>2:return {} # only the short authored action labels
	var line_h:=ceilf(font.get_height(px))+2.
	var pos:=Vector2(right-width,at.y-49.*k-(lines.size()-1)*line_h)
	var ink:=Rect2(pos-Vector2(2.,font.get_ascent(px)+2.),Vector2(width+4.,(lines.size()-1)*line_h+font.get_height(px)+4.))
	if ink.position.x<0. or ink.position.y<0. or ink.end.x>viewport_size().x:return {}
	return {"lines":lines,"font":font,"px":px,"at":pos,"line_h":line_h,"width":width,"ink":ink}

func _draw() -> void:
	if menu_open:return
	super._draw()
	if _driver_selector_visible() and range_popup_open:
		var k:=control_scale()
		var panel:=_range_popup_rect()
		draw_rect(panel,Color("#122124ee"))
		draw_rect(panel,Color("#b4d7c855"),false,1.*k)
		for i in 4:
			var row:=Rect2(panel.position+Vector2(0.,i*panel.size.y/4.),Vector2(panel.size.x,panel.size.y/4.))
			var is_current:bool=RANGE_VALUES[i]==selected_range
			if is_current:draw_rect(row.grow(-2.*k),Color("#42987777"))
			elif i>0:draw_line(row.position,row.position+Vector2(row.size.x,0),Color("#b4d7c833"),1.*k)
			var font:=ThemeDB.fallback_font
			var px:=maxi(13,roundi(23.*k))
			var at:=row.position+Vector2(0.,(row.size.y+font.get_ascent(px)-font.get_descent(px))*.5)
			draw_string(font,at,RANGE_LABELS[i],HORIZONTAL_ALIGNMENT_CENTER,row.size.x,px,Color("#b4ffcc") if is_current else Color("#f4f8f4"))
	var caption := _prop_name_layout()
	if not caption.is_empty():
		draw_string_outline(ThemeDB.fallback_font,caption.at,caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.px,2,Color("#112024"))
		draw_string(ThemeDB.fallback_font,caption.at,caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.px,Color("#fff4cf"))
	if enabled and hud_visible and prop_available and prop_equipped:
		var k:=control_scale()
		var size_px:=maxi(12,roundi(17*k))
		var at:=Vector2(viewport_size().x-92*k,127*k)
		var label:="↻  ∞" if prop_reloading else "%d  ∞"%prop_charges
		draw_string_outline(ThemeDB.fallback_font,at,label,HORIZONTAL_ALIGNMENT_CENTER,90*k,size_px,3,Color("#112024"))
		draw_string(ThemeDB.fallback_font,at,label,HORIZONTAL_ALIGNMENT_CENTER,90*k,size_px,Color("#fff4cf"))
		if prop_ready and prop_aimed:
			var center:=viewport_size()*.5
			draw_circle(center,2.7*k,Color("#151b1f"))
			draw_circle(center,1.4*k,Color("#f4ead7"))
	var market_caption:=_market_context_layout()
	if not market_caption.is_empty():
		for i in market_caption.lines.size():
			var at:Vector2=market_caption.at+Vector2(0.,i*market_caption.line_h)
			draw_string_outline(market_caption.font,at,market_caption.lines[i],HORIZONTAL_ALIGNMENT_RIGHT,market_caption.width,market_caption.px,3,Color("152520"))
			draw_string(market_caption.font,at,market_caption.lines[i],HORIZONTAL_ALIGNMENT_RIGHT,market_caption.width,market_caption.px,Color("fff3ce"))
	if enabled and hud_visible and context_icon=="vehicle_door" and not context_label.is_empty() and not vehicle_mode:
		var centers:=action_centers()
		if centers.has(&"context"):
			var at:Vector2=centers[&"context"]
			var scale_factor:=control_scale()
			var font:=get_theme_default_font()
			var start:=at+Vector2(-154.,-49.)*scale_factor
			var width:=roundi(204.*scale_factor)
			var px:=maxi(12,roundi(16.*scale_factor))
			draw_string_outline(font,start,context_label,HORIZONTAL_ALIGNMENT_RIGHT,width,px,3,Color("152520"))
			draw_string(font,start,context_label,HORIZONTAL_ALIGNMENT_RIGHT,width,px,Color("fff3ce"))

var _swim_depth_mode:=0
var _swim_air_fraction:=1.

func set_solo_swim_hud(active:bool,depth_mode:int,air_fraction:float)->void:
	set_swimming_mode(active)
	var air:=roundf(clampf(air_fraction,0.,1.)*32.)/32. if depth_mode==2 else 1.
	if _swim_depth_mode==depth_mode and _swim_air_fraction==air:return
	_swim_depth_mode=depth_mode
	_swim_air_fraction=air
	queue_redraw()
