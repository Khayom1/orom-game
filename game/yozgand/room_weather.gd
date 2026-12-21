extends "res://game/yozgand/district_weather.gd"
## Optional shared regional weather. Identical district minute -> same wet road;
## shelter, device quality and rain near the camera are still local. No weather
## packets/extra rounds, synchronized physics ownership or second timekeeper.
const START := preload("res://game/yozgand/market_day.gd").START
const CYCLE:=830.
const BASE_SEED:=198807
var session:CanvasLayer
var clock:Callable
var index:=-1
var begins:=0.
var active_weather:=false
var scaled_age:=0.
var suspended:=false
func setup_room(s:CanvasLayer,source:Callable,lighting:Node)->void:
	session=s;clock=source
	setup(s.world,s.viewport,lighting,s._quality())
func _configure_window(id:int)->void:
	index=id
	_random.seed=BASE_SEED+id*25247
	begins=_random.randf_range(210.,400.)
	_span=_random.randf_range(SHOWER_SECONDS.x,SHOWER_SECONDS.y)
	_drying=_random.randf_range(DRYING_SECONDS.x,DRYING_SECONDS.y)
	_peak=_random.randf_range(.75,1.)
	_wind=Vector2(_random.randf_range(-.34,.34),_random.randf_range(-.24,.24))
func amounts(stamp:float)->Vector2:
	if not is_finite(stamp) or stamp<START:return Vector2.ZERO
	var elapsed:=stamp-float(START)
	var i:=floori(elapsed/CYCLE)
	if i!=index:_configure_window(i)
	scaled_age=elapsed-float(i)*CYCLE-begins
	if scaled_age<=0. or scaled_age>=_span+_drying:return Vector2.ZERO
	return Vector2(_peak*smoothstep(0.,SHOWER_RAMP,scaled_age)*(1.-smoothstep(_span-SHOWER_RAMP,_span,scaled_age)),
		_peak*smoothstep(1.,16.,scaled_age)*(1.-smoothstep(_span,_span+_drying,scaled_age)))
func clear_weather()->void:
	if is_instance_valid(_land) and active_weather:
		_land.set_district_weather(0.,0.)
		_update_breeze(0.,Vector2.ZERO)
	active_weather=false
	if is_instance_valid(_drops):_drops.hide()
func _physics_process(delta:float)->void:
	if not is_instance_valid(session) or not session.active() or not clock.is_valid():return
	if session._app_paused or not session._app_focused:
		if not suspended:
			suspended=true
			if is_instance_valid(_drops):_drops.hide()
		return
	if suspended:_update_in=0.;_roof_in=0.;suspended=false
	_update_in-=delta
	if _update_in>0.:return
	_update_in=UPDATE_STEP
	var v:=amounts(float(clock.call()))
	if v==Vector2.ZERO:clear_weather();return
	active_weather=true;_land.set_district_weather(v.x,v.y)
	_update_breeze(v.x,_wind)
	if v.x<.025:
		if is_instance_valid(_drops):_drops.hide()
		return
	var lens:=_view.get_camera_3d()
	if not is_instance_valid(lens) or not is_instance_valid(session.visitor):return
	var cabin:bool=is_instance_valid(session.fleet) and session.fleet.aboard and session.fleet._interior
	_age=scaled_age;_set_drops(v.x,lens.global_position,session.visitor.get_rid(),cabin,UPDATE_STEP)
