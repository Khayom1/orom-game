extends SceneTree
## Inspection instance of actual Main. The fixture changes sample civil times,
## never resident transforms, facing, velocity, route, phase or arrival flags.
const Main = preload("res://game/main.tscn")
const Climate = preload("res://game/climate.gd")
const Adapter = preload("res://qa/lr068_calendar_main_adapter.gd")
const ROSTER := "res://assets/population/roster.v1.json"
const ROSTER_BLOB := "9dfcf67d2bb1923ff98533747bcb6a2ab31204c3"
const START := Vector3(-230.0,34.07,777.55)
const WATCHDOG_MS := 150000

var _game: Node3D
var _life: Node3D
var _site: Node3D
var _zebo: Node3D
var _said: Node3D
var _limit := 0
var _passed := 0
var _failed := 0
var _stats: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(name: String, ok: bool, detail: Variant = "") -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))
	return ok

func _civil(total_hours: float) -> void:
	_game.climate.elapsed_seconds = (total_hours-Climate.START_HOUR)*Climate.SECONDS_PER_HOUR
	_game._update_climate(0.0)

func _game_step() -> float:
	return 1.0/float(Engine.physics_ticks_per_second)

func _ready_wait() -> bool:
	var due := mini(_limit,Time.get_ticks_msec()+45000)
	while Time.get_ticks_msec()<due:
		await physics_frame
		if _game.world_stream.is_area_ready(START,14) and _life.near_sites.has("bogiston"):
			var ground: Node3D = _life.near_sites["bogiston"]
			if ground.nav_ready and ground.startup_pending.is_empty():
				return true
	return false

func _wait_for_start_seat() -> bool:
	var due := mini(_limit,Time.get_ticks_msec()+45000)
	while Time.get_ticks_msec()<due:
		await physics_frame
		if _zebo.is_physics_processing() and _zebo.daily_activity=="family_time" and _zebo.arrived \
				and _zebo.seated and String(_zebo.goal_id).begins_with("bog_home_02_sofa"):
			return true
	return false

func _run() -> void:
	root.size = Vector2i(1280,720)
	Engine.max_fps = 0
	_limit = Time.get_ticks_msec()+WATCHDOG_MS
	var roster := _fixture_roster()
	if not _check("exact #56 roster and genuinely authored existing household",not roster.is_empty()):
		await _finish()
		return
	_game = Main.instantiate()
	_game.inspection = true
	root.add_child(_game)
	# Drive the same 1 game minute per foreground second through _update_climate
	# once per physics frame while watching a walk. Wall clock is used only
	# for watchdogs, never to award successful in-game motion.
	_game.frame_sampling_active = false
	_life = _game.rural_life
	_game.player.enabled = false
	_game.player.set_physics_process(false)
	_game.player.first_person = true
	_game.player.position = START
	_game.player.reset_motion()
	_civil(54.92) # day 2 06:55; normal pre-gardening seated family intent.
	_game._update_rural_observers()
	var ready := await _ready_wait()
	if not _check("normal streaming provides a single active native Bogiston site",ready):
		await _finish()
		return
	_site = _life.near_sites["bogiston"]
	_zebo = _life.resident_by_id("bog_zebo")
	_said = _life.resident_by_id("bog_said")
	if not _check("same two original resident instances; six local bodies, 12 old rural IDs",
			is_instance_valid(_zebo) and is_instance_valid(_said) and _site.owns(_zebo) and _site.owns(_said)
			and _life.records.size()==12 and _site.humans.size()==6 and not _game.world_save.enabled):
		await _finish()
		return
	_game.player.enabled = true
	_game.player.set_physics_process(true)
	if not _check("ordinary native morning reaches original sofa without fixture actor changes",await _wait_for_start_seat()):
		await _finish()
		return
	var entry_ids := _ids()
	var sofa := String(_zebo.goal_id)
	var start_source := _zebo.global_position
	var adapter := Adapter.new()
	var linkage := adapter.configure(_game,_site,_zebo,roster)
	if not _check("approved planner blob plus two physical waypoint routes from the real sofa",linkage.get("ok",false),linkage):
		await _finish()
		return
	var dry := adapter.plan_day(_game.climate.conditions)
	var before := adapter.departure(dry)
	if not _check("exact dry calendar gives real yard intent with finite, explicit travel time",
			before.get("ok",false) and dry.day_index==2 and dry.weather=="clear",before):
		await _finish()
		return
	var others_before := String(_said.goal_id)
	var foreign := adapter.dispatch_dry_departure(_game,_site,_said,dry)
	var premature := adapter.dispatch_dry_departure(_game,_site,_zebo,dry)
	_check("refuse another native resident and the pre-departure minute",
		foreign.get("reason")=="wrong_actor_offline_authority_or_site"
		and premature.get("reason")=="not_calendar_departure" and _said.goal_id==others_before and _zebo.goal_id==sofa)
	# No simulation frame or transform reset between civil selection and
	# one ordinary destination request at the authored departure interval.
	_civil(48.0+(float(before["start"])+.02)/60.0)
	var dispatched := adapter.dispatch_dry_departure(_game,_site,_zebo,dry)
	var scheduled := (dispatched.get("ok",false) and dispatched.get("pose_unchanged",false)
		and _zebo.global_position.is_equal_approx(start_source) and not _zebo.route.is_empty()
		and _zebo.goal_id==Adapter.GARDEN and _said.goal_id==others_before)
	if not _check("one calendar-authorized request installs an ordinary walk, not an arrival",scheduled,dispatched):
		await _finish()
		return
	var dry_budget := int(dispatched["must_arrive_by"])-int(dispatched["start"])
	var dry_motion := await _track("garden",Adapter.GARDEN,dry_budget,false)
	_stats["dry"] = {"day":dry.day_index,"logical":before,"native":dry_motion}
	var dry_ok := (bool(dry_motion["arrived"]) and _zebo.goal_id==Adapter.GARDEN \
		and not _zebo.seated and float(dry_motion["end_minute"])<=float(dispatched["must_arrive_by"]) \
		and float(dry_motion["travel_m"])>2.0 and int(dry_motion["moving_ticks"])>=20 \
		and float(dry_motion["max_step_m"])<.28 and float(dry_motion["ground_ratio"])>=.95)
	if not _check("bounded actual dry footsteps, floor contact and arrival before the calendar slot",dry_ok,dry_motion):
		await _finish()
		return
	var rain_origin := _zebo.global_position
	_civil(108.7) # day 4 12:42 cyclic heavy rain; skipped elapsed days not simulated.
	var rainy := adapter.plan_day(_game.climate.conditions)
	var refusal := adapter.wet_refusal(_game,_site,_zebo,rainy)
	var unchanged_conditions: Dictionary = _game.climate.conditions.duplicate(true)
	unchanged_conditions["rain"] = 0.0 # planning-only same-day counterfactual, never applied to Main.
	var same_day_dry := adapter.departure(adapter.plan_day(unchanged_conditions))
	if not _check("actual heavy rain cancels garden while a dry same-day calendar would permit it",
			refusal.get("ok",false) and refusal.get("dispatch")==false and same_day_dry.get("ok",false)
			and game_day_ok(rainy) and _zebo.global_position.is_equal_approx(rain_origin)
			and float(_game.climate.conditions.rain)>=.62,refusal):
		await _finish()
		return
	var refused := adapter.dispatch_dry_departure(_game,_site,_zebo,rainy)
	_check("no adapter installs or forces a rain route",not refused.get("ok",false))
	var wet_motion := await _track("shelter",String(refusal["native_destination"]),
		int(refusal["native_budget_seconds"]),true)
	_stats["wet"] = {"day":rainy.day_index,"rain":_game.climate.conditions.rain,"cancel":refusal,
		"counterfactual_dry":same_day_dry,"native":wet_motion}
	_check("stock rain logic walks back through the ordinary route and sits inside",
		bool(wet_motion["arrived"]) and _site.home_contains("bog_home_02",_zebo.global_position)
		and float(wet_motion["travel_m"])>2.0 and int(wet_motion["moving_ticks"])>=20
		and float(wet_motion["max_step_m"])<.28 and float(wet_motion["ground_ratio"])>=.95,wet_motion)
	var snapshot: Dictionary = _life.save_state()
	_check("both original bodies, unchanged 12 actor IDs and still-valid in-memory v1 state, no write",
		_life.resident_by_id("bog_said")==_said and _life.resident_by_id("bog_zebo")==_zebo \
			and _ids()==entry_ids and snapshot.version==1 and snapshot.records.size()==12 \
			and _life._validate_saved(snapshot) and not _game.world_save.enabled and _game.world_save.saves==0)
	await _finish()

static func game_day_ok(plan: Dictionary) -> bool:
	return plan.get("ok")==true and plan.get("day_index")==4 and plan.get("weather")=="storm"

func _track(activity: String, expected: String, budget: int, seat: bool) -> Dictionary:
	var previous: Vector3 = _zebo.global_position
	var metres := 0.0
	var max_step := 0.0
	var floor_count := 0
	var moving := 0
	var ticks := 0
	var arrived := false
	var native_slot := 0
	var dt := _game_step()
	for step in ceili(float(budget)/dt):
		if Time.get_ticks_msec()>=_limit:
			break
		await physics_frame
		ticks += 1
		_game._update_climate(dt)
		var at: Vector3 = _zebo.global_position
		var step_m := Vector2(previous.x,previous.z).distance_to(Vector2(at.x,at.z))
		max_step = maxf(max_step,at.distance_to(previous))
		if step_m>.003 and not _zebo.seated:
			metres += step_m
			moving += 1
			floor_count += int(_zebo.is_on_floor())
		previous = at
		native_slot = maxi(native_slot,_zebo.route.size())
		if _zebo.daily_activity==activity and _zebo.goal_id==expected and _zebo.arrived \
				and bool(_zebo.seated)==seat:
			arrived = true
			break
	return {"arrived":arrived,"engine_seconds":ticks*dt,"budget_seconds":budget,"waypoint_peak":native_slot,
		"end_minute":float(_game.climate.conditions.hour)*60.0,"travel_m":metres,"moving_ticks":moving,
		"grounded_ticks":floor_count,"ground_ratio":float(floor_count)/maxf(1.0,float(moving)),"max_step_m":max_step,
		"goal":String(_zebo.goal_id)}

func _ids() -> Array:
	var ids: Array = _life.records.keys()
	ids.sort()
	return ids

static func _fixture_roster() -> Dictionary:
	if not FileAccess.file_exists(ROSTER):
		return {}
	var bytes := FileAccess.get_file_as_bytes(ROSTER)
	var hasher := HashingContext.new()
	if hasher.start(HashingContext.HASH_SHA1)!=OK \
			or hasher.update(("blob %d"%bytes.size()).to_utf8_buffer())!=OK \
			or hasher.update(PackedByteArray([0]))!=OK or hasher.update(bytes)!=OK \
			or hasher.finish().hex_encode()!=ROSTER_BLOB:
		return {}
	var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not data is Dictionary or not data.get("households") is Array:
		return {}
	for row: Dictionary in data["households"]:
		if row["id"]=="bog_family_02":
			return row
	return {}

func _finish() -> void:
	if is_instance_valid(_game):
		_game.queue_free()
		for i in 4:
			await physics_frame
	print("LR068_CALENDAR_MAIN ",JSON.stringify({"passed":_passed,"failed":_failed,"measured":_stats}))
	quit(0 if _failed==0 else 1)
