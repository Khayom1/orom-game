extends "res://game/touch_controls.gd"
## Old optional visits remain isolated; the primary district has its own handset.
const PROP_NAME_TJ := "Макаров"
var has_handset:=false
var prop_available:=false
var prop_equipped:=false
var punch_available:=false
var prop_ready:=false
var prop_charges:=0
var prop_reloading:=false
var prop_aimed:=false
var _prop_taps:Dictionary={}

func set_prop_hud(available:bool,equipped:bool,ready:bool,count:int,reloading:bool,aimed:bool,can_punch:bool=false)->void:
	if prop_available==available and prop_equipped==equipped and prop_ready==ready and prop_charges==count and prop_reloading==reloading and prop_aimed==aimed and punch_available==can_punch:return
	punch_available=can_punch
	prop_available=available;prop_equipped=equipped;prop_ready=ready;prop_charges=count;prop_reloading=reloading;prop_aimed=aimed
	queue_redraw()

func action_centers() -> Dictionary:
	var shown := super.action_centers()
	shown.erase(&"settings")
	if not has_handset:shown.erase(&"phone")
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
	return shown

func _action_chrome(action:StringName)->bool:
	return action!=&"prop_refill" # Reload is the small ammo text, not a third button.

func _action_at(at:Vector2)->StringName:
	var hit:=super._action_at(at)
	if hit==&"prop_refill":
		var f:=control_scale()
		var center:Vector2=action_centers()[hit]
		if not Rect2(center-Vector2(37,17)*f,Vector2(74,34)*f).has_point(at):return &""
	return hit

func _begin_action(action: StringName, owner: int) -> void:
	# A tap must end on its own icon. An incoming drag or Android cancellation
	# cannot accidentally equip/use it. No keyboard/global automatic equip.
	if action in [&"solo_punch",&"prop_icon",&"prop_use",&"prop_aim",&"prop_refill"]:
		_prop_taps[owner]=action
		return
	# A district door selects its seat with a single ordinary tap.
	# The separately archived coastline retains its hold-to-open menu.
	if action == &"context" and context_action in [&"vehicle_enter",&"district_vehicle_enter"]:
		_activate(action)
		return
	super._begin_action(action, owner)

func _release_finger(index:int,canceled:bool=false)->void:
	var action:StringName=_prop_taps.get(index,&"")
	_prop_taps.erase(index)
	super._release_finger(index,canceled)
	if not canceled and not action.is_empty() and enabled and hud_visible and not menu_open and action_centers().has(action):
		_activate(action)

func reset_input()->void:
	_prop_taps.clear()
	super.reset_input()

func _in_move_region(at: Vector2) -> bool:
	return not (vehicle_mode and not driver_controls) and super._in_move_region(at)

func _activate(action: StringName) -> void:
	if vehicle_mode and not driver_controls and action in [&"accelerate",&"brake",&"reverse",&"horn",&"lights"]:
		return
	super._activate(action)

func _draw_icon(action: StringName, c: Vector2, s: float, ink: Color) -> void:
	match action:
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
	if action==&"context" and context_icon=="vehicle_door":
		var body:=PackedVector2Array([c+Vector2(-14,13)*s,c+Vector2(-14,-4)*s,c+Vector2(-7,-14)*s,c+Vector2(9,-14)*s,c+Vector2(15,-4)*s,c+Vector2(15,13)*s,c+Vector2(-14,13)*s])
		draw_polyline(body,ink,2.2*s,true)
		draw_line(c+Vector2(-13,-4)*s,c+Vector2(14,-4)*s,ink,2.*s,true)
		draw_line(c+Vector2(4,2)*s,c+Vector2(10,2)*s,ink,2.*s,true)
		return
	super._draw_icon(action,c,s,ink)

var menu_open := false

func _input(event: InputEvent) -> void:
	if menu_open:return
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

func _draw() -> void:
	if menu_open:return
	super._draw()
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
	if enabled and hud_visible and (context_icon=="vehicle_door" or context_action==&"district_opening") and not context_label.is_empty() and not vehicle_mode:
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
