extends CanvasLayer
## Render callbacks timed with the monotonic clock. This is not GPU completion
## or Android presentation timing, and never derives FPS from a configured cap.
signal frame_observed(interval_ms:float,timestamp_usec:int,draw_index:int)
signal foreground_changed(active:bool)
const CAPS := [30,60,120]
const WINDOW_CAPACITY := 240
const WINDOW_USEC := 1000000.0
const WARMUP_USEC := 250000.0
const SLOW_FRAME_USEC := 250000.0
const SLOW_FRAME_CAPACITY := 8
var enabled:=false
var capture_enabled:=false
var foreground:=true
var label:Label
var _intervals:=PackedFloat64Array()
var _head:=0
var _count:=0
var _sum_usec:=0.0
var _warmup_usec:=0.0
var _previous_usec:=0
var _previous_draw:=-1
var _text_usec:=0
var _rendering_available:=false
var observed_intervals:=0
var duplicate_callbacks:=0
var skipped_draw_indices:=0
var _application_paused:=false
var _application_focused:=true
var _displayed_measurement:Dictionary={}
var _last_interval_ms:=0.0
var _last_interval_observed_index:=0
var _recent_slow_frames:Array[Dictionary]=[]

static func frame_cap(index:int)->int:
	return CAPS[clampi(index,0,CAPS.size()-1)]

static func safe_origin(viewport_size:Vector2,window_rect:Rect2i,safe_rect:Rect2i)->Vector2:
	var padding:=Vector2(12,12)
	if window_rect.size.x<=0 or window_rect.size.y<=0:return padding
	var clear:=window_rect.intersection(safe_rect)
	if not clear.has_area():return padding
	var offset:=Vector2(clear.position-window_rect.position)
	return offset*viewport_size/Vector2(window_rect.size)+padding

func _ready()->void:
	name="PerformanceMeter";layer=70;process_mode=Node.PROCESS_MODE_ALWAYS
	_intervals.resize(WINDOW_CAPACITY)
	label=Label.new();label.name="ActualFPS";label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",18)
	label.add_theme_color_override("font_color",Color(.94,1,.94))
	var style:=StyleBoxFlat.new();style.bg_color=Color(.015,.035,.04,.76)
	style.set_corner_radius_all(7);style.set_content_margin_all(7)
	label.add_theme_stylebox_override("normal",style)
	add_child(label);label.visible=enabled
	_rendering_available=DisplayServer.get_name()!="headless"
	get_viewport().size_changed.connect(_update_layout)
	RenderingServer.frame_post_draw.connect(_on_frame_post_draw)
	_update_layout();_refresh_text()

func set_enabled(value:bool)->void:
	var was_active:=enabled or capture_enabled
	enabled=value
	if not was_active or not (enabled or capture_enabled):_reset_window()
	if is_instance_valid(label):label.visible=enabled;_refresh_text()

func set_capture_enabled(value:bool)->void:
	if capture_enabled==value:return
	capture_enabled=value
	# A new recording gets a fresh first frame, never a pre-Start interval.
	if value or not enabled:_reset_window()

func set_foreground(value:bool)->void:
	if foreground==value:return
	foreground=value;_reset_window();_refresh_text()
	foreground_changed.emit(value)

func _reset_window()->void:
	_head=0;_count=0;_sum_usec=0;_warmup_usec=0;_previous_usec=0;_previous_draw=-1;_text_usec=0
	_last_interval_ms=0;_last_interval_observed_index=0;_recent_slow_frames.clear()
	if _intervals.size()!=WINDOW_CAPACITY:_intervals.resize(WINDOW_CAPACITY)

func _on_frame_post_draw()->void:
	if not _rendering_available or not foreground or not (enabled or capture_enabled):return
	_observe_frame(Time.get_ticks_usec(),Engine.get_frames_drawn())

func _observe_frame(now_usec:int,draw_index:int)->void:
	# Kept separate so native unit fixtures can explicitly test clock sequences;
	# production calls it only from the actual RenderingServer post-draw signal.
	if not foreground or not (enabled or capture_enabled):return
	if _previous_usec==0:
		_previous_usec=now_usec;_previous_draw=draw_index;return
	if now_usec<=_previous_usec or draw_index<=_previous_draw:
		duplicate_callbacks+=1;return
	var interval:=float(now_usec-_previous_usec)
	_warmup_usec+=interval
	skipped_draw_indices+=maxi(0,draw_index-_previous_draw-1)
	_previous_usec=now_usec;_previous_draw=draw_index
	if _count==WINDOW_CAPACITY:
		_sum_usec-=_intervals[_head];_head=(_head+1)%WINDOW_CAPACITY;_count-=1
	_intervals[(_head+_count)%WINDOW_CAPACITY]=interval;_sum_usec+=interval;_count+=1
	# Keep a complete long frame in the window. Large active stalls are data,
	# not outliers; only an explicit lifecycle reset excludes background time.
	while _count>1 and _sum_usec-_intervals[_head]>=WINDOW_USEC:
		_sum_usec-=_intervals[_head];_head=(_head+1)%WINDOW_CAPACITY;_count-=1
	observed_intervals+=1
	_last_interval_ms=interval/1000.0;_last_interval_observed_index=observed_intervals
	if interval>=SLOW_FRAME_USEC:
		_recent_slow_frames.append({"interval_ms":_last_interval_ms,"observed_index":observed_intervals,"draw_index":draw_index,"timestamp_usec":now_usec})
		if _recent_slow_frames.size()>SLOW_FRAME_CAPACITY:_recent_slow_frames.pop_front()
	frame_observed.emit(interval/1000.0,now_usec,draw_index)
	if now_usec-_text_usec>=250000:
		_text_usec=now_usec;_refresh_text()

func readout()->Dictionary:
	var warm:=not foreground or _count==0 or _warmup_usec<WARMUP_USEC
	return {"fps":0.0 if warm else float(_count)*1000000.0/_sum_usec,"warming":warm,"window_intervals":_count,"window_ms":_sum_usec/1000.0,"enabled":enabled,"capturing":capture_enabled,"foreground":foreground,"observed_intervals":observed_intervals,"duplicate_callbacks":duplicate_callbacks,"skipped_draw_indices":skipped_draw_indices,"timing_source":"monotonic_rendering_server_frame_post_draw","presentation_timing":false,"displayed_measurement":_displayed_measurement.duplicate(),"last_interval_ms":_last_interval_ms,"last_interval_observed_index":_last_interval_observed_index,"recent_slow_frames":_recent_slow_frames.duplicate(true)}

func _refresh_text()->void:
	if not is_instance_valid(label):return
	var info:=readout()
	label.text="FPS: …" if info.warming else ("FPS: %.1f"%float(info.fps) if float(info.fps)<10.0 else "FPS: %d"%roundi(float(info.fps)))
	# Text is intentionally refreshed at most four times per second. Preserve
	# its actual measured window; diagnostics must not compare this label with
	# a newer frame window that has not yet been displayed.
	_displayed_measurement={"fps":info.fps,"warming":info.warming,"window_intervals":info.window_intervals,"window_ms":info.window_ms,"observed_index":observed_intervals,"draw_index":_previous_draw}
	label.tooltip_text="Кадрҳои рендершуда · вақти воқеӣ"

func _update_layout()->void:
	if not is_instance_valid(label):return
	if not _rendering_available:label.position=Vector2(12,12);return
	var rect:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
	label.position=safe_origin(get_viewport().get_visible_rect().size,rect,DisplayServer.get_display_safe_area())

func _notification(what:int)->void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_application_paused=true
		NOTIFICATION_APPLICATION_FOCUS_OUT:_application_focused=false
		NOTIFICATION_APPLICATION_RESUMED:_application_paused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_application_focused=true
		_:return
	set_foreground(not _application_paused and _application_focused)
	_update_layout()

func _exit_tree()->void:
	if RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):RenderingServer.frame_post_draw.disconnect(_on_frame_post_draw)
