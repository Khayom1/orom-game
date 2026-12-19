extends "res://game/touch_controls.gd"
## Old optional visits remain isolated; the primary district has its own handset.
const SafeArea=preload("res://game/yozgand/handset_safe_area.gd")
var _safe:=Rect2()

func _ready()->void:
	super._ready()
	get_viewport().size_changed.connect(_refresh_safe)
	_refresh_safe()

func _refresh_safe()->void:
	_safe=SafeArea.bounds(viewport_size())
	queue_redraw()

var has_handset:=false
func action_centers() -> Dictionary:
	var shown := super.action_centers()
	shown.erase(&"settings")
	if not has_handset:shown.erase(&"phone")
	if _safe.has_area() and _safe!=Rect2(Vector2.ZERO,viewport_size()):
		var full:=viewport_size()
		for key in shown:
			var pt:Vector2=shown[key]
			pt.x-=(full.x-_safe.end.x)
			pt.y+=_safe.position.y if key in [&"camera",&"phone"] else _safe.end.y-full.y
			shown[key]=pt
	return shown

func _begin_action(action: StringName, owner: int) -> void:
	# A district door selects its seat with a single ordinary tap.
	# The separately archived coastline retains its hold-to-open menu.
	if action == &"context" and context_action in [&"vehicle_enter",&"district_vehicle_enter"]:
		_activate(action)
		return
	super._begin_action(action, owner)

func _in_move_region(at: Vector2) -> bool:
	return not (vehicle_mode and not driver_controls) and super._in_move_region(at)

func _activate(action: StringName) -> void:
	if vehicle_mode and not driver_controls and action in [&"accelerate",&"brake",&"reverse",&"horn",&"lights"]:
		return
	super._activate(action)

func _draw_icon(action: StringName, c: Vector2, s: float, ink: Color) -> void:
	if action==&"context" and context_icon=="vehicle_door":
		var body:=PackedVector2Array([c+Vector2(-14,13)*s,c+Vector2(-14,-4)*s,c+Vector2(-7,-14)*s,c+Vector2(9,-14)*s,c+Vector2(15,-4)*s,c+Vector2(15,13)*s,c+Vector2(-14,13)*s])
		draw_polyline(body,ink,2.2*s,true)
		draw_line(c+Vector2(-13,-4)*s,c+Vector2(14,-4)*s,ink,2.*s,true)
		draw_line(c+Vector2(4,2)*s,c+Vector2(10,2)*s,ink,2.*s,true)
		return
	super._draw_icon(action,c,s,ink)

var menu_open := false

func _input(event: InputEvent) -> void:
	if not menu_open: super._input(event)

func _draw() -> void:
	if menu_open:return
	super._draw()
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
