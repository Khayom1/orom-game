extends RefCounted
## QA only: interpret a single real calendar-backed yard departure. Existing
## game route application remains authoritative over walls, doors and seats.
const ACTOR := "bog_zebo"
const FAMILY := "bog_family_02"
const HOME := "bog_home_02"
const SITE := "bogiston"
const GARDEN := "bog_home_02_garden_b"
const PLANNER_PATH := "res://game/lr068_household_calendar.gd"
const PLANNER_BLOB := "2613855dfa755c7d47e4909d31c463710bd8e965"
const MAX_DRY_SECONDS := 24
const MAX_WET_SECONDS := 36
const UNHURRIED_METRES_PER_GAME_MINUTE := 0.65

var _minute_budget := 0
var _back_budget := 0
var _roster: Dictionary = {}
var _planner: Variant
var _dispatched := {}

func configure(game: Node3D, site: Node3D, actor: Node3D, roster: Dictionary) -> Dictionary:
	if not _scope(game,site,actor) or not bool(actor.seated) or not actor.arrived \
			or not site.home_contains(HOME,actor.global_position) \
			or roster.get("id")!=FAMILY or roster.get("site_id")!=SITE or not roster.get("home_binding") is Dictionary \
			or roster["home_binding"].get("state")!="existing_home" or roster["home_binding"].get("home_id")!=HOME:
		return _hold("wrong_scope_or_unverified_household")
	var matched := 0
	for person: Variant in roster.get("members",[]):
		if person is Dictionary and person.get("id")==ACTOR and person.get("day_role")=="gardening" \
				and person.get("routine")=="garden" and person.get("life_stage")=="adult":
			matched += 1
	if matched!=1 or not _exact_script():
		return _hold("exact_calendar_or_resident_role_unavailable")
	var target: Dictionary = site.choose_goal(actor,"garden")
	if target.get("id")!=GARDEN or not target.get("at") is Vector3 or bool(target.get("seat",true)):
		return _hold("existing_garden_marker_unavailable")
	var from: Vector3 = actor.global_position
	var to: Vector3 = target["at"]
	var outward := _measure_route(site,from,to)
	var inbound := _measure_route(site,to,from)
	if outward.is_empty() or inbound.is_empty():
		return _hold("physical_route_not_available")
	_minute_budget = mini(MAX_DRY_SECONDS,ceili(float(outward["metres"])/UNHURRIED_METRES_PER_GAME_MINUTE)+8)
	_back_budget = mini(MAX_WET_SECONDS,ceili(float(inbound["metres"])/UNHURRIED_METRES_PER_GAME_MINUTE)+10)
	_roster = roster.duplicate(true)
	return {"ok":true,"from":actor.goal_id,"target":GARDEN,"outbound":outward,"inbound":inbound,
		"outbound_budget_calendar_minutes":_minute_budget,"inbound_budget_calendar_minutes":_back_budget}

func plan_day(conditions: Dictionary, epoch_weekday: int = 0) -> Dictionary:
	if _planner==null or _roster.is_empty() or not conditions.get("day") is int \
			or not conditions.get("rain") is float or float(conditions["rain"])<0.0:
		return _hold("unverified_climate_or_planner")
	var rain := float(conditions["rain"])
	# Existing game exposure threshold allows rain > .08 to trigger its own
	# shelter choice; a heavy sample for this pilot maps to the calendar's
	# conservative no-outdoor-work weather. It is not a weather forecast.
	var weather := "storm" if rain>=0.62 else ("rain" if rain>0.08 else "clear")
	var request := {"day_index":conditions["day"],"weekday0":epoch_weekday,"seed":984311,
		"season":"spring","weather":weather,
		"sunrise_min":360,"sunset_min":1080,"household":_roster.duplicate(true),
		"locations":[
			{"id":HOME,"site_id":SITE,"kind":"home","outdoors":false,"household_id":FAMILY},
			{"id":GARDEN,"site_id":SITE,"kind":"yard","outdoors":true,"household_id":FAMILY}],
		"routes":[
			{"from":HOME,"to":GARDEN,"minutes":_minute_budget,"sheltered":false,"minors_safe":false},
			{"from":GARDEN,"to":HOME,"minutes":_back_budget,"sheltered":false,"minors_safe":false}],
		"care":[]}
	return _planner.new().plan_day(request)

func departure(plan: Dictionary) -> Dictionary:
	if not _valid_plan(plan):
		return _hold("invalid_calendar_day")
	var items: Array = plan["plans"][ACTOR]
	for i in range(items.size()-1):
		var walk: Dictionary = items[i]
		var garden: Dictionary = items[i+1]
		if walk.get("kind")=="travel" and walk.get("from")==HOME and walk.get("place")==GARDEN \
				and garden.get("kind")=="garden" and garden.get("place")==GARDEN \
				and walk["end"]==garden["start"] and walk["end"]-walk["start"]==_minute_budget:
			return {"ok":true,"start":walk["start"],"must_arrive_by":walk["end"],"work_end":garden["end"]}
	return _hold("calendar_declines_outdoor_activity")

func dispatch_dry_departure(game: Node3D, site: Node3D, actor: Node3D, plan: Dictionary) -> Dictionary:
	if not _scope(game,site,actor):
		return _hold("wrong_actor_offline_authority_or_site")
	var conditions: Dictionary = game.climate.conditions
	var walk := departure(plan)
	if not walk.get("ok",false) or plan.get("weather")!="clear" \
			or self._dispatched.has(conditions.get("day")) or float(conditions.get("rain",1.0))>.08:
		return _hold("calendar_or_conditions_declined")
	var minute := floori(float(conditions["hour"])*60.0+0.000001)
	if plan.get("day_index")!=conditions.get("day") or minute!=walk["start"]:
		return _hold("not_calendar_departure")
	# Never override native shelter, collision avoidance, threat, hunger,
	# paid shifts, conversation, or trip authority.
	if site.needs_shelter() or site.select_activity(actor) not in ["garden","walk","family_time","tea","phone"] \
			or not actor.arrived or not bool(actor.seated) or not site.home_contains(HOME,actor.global_position):
		return _hold("stock_safety_or_household_availability")
	var goal: Dictionary = site.choose_goal(actor,"garden")
	if goal.get("id")!=GARDEN or bool(goal.get("seat",true)):
		return _hold("garden_goal_unavailable")
	var planned_route := _measure_route(site,actor.global_position,goal["at"])
	if planned_route.is_empty() or float(planned_route["metres"])/UNHURRIED_METRES_PER_GAME_MINUTE>float(_minute_budget):
		return _hold("current_path_exceeds_walk_budget")
	var origin: Vector3 = actor.global_position
	if not site._begin_plan(actor,"garden",goal):
		return _hold("native_route_refused")
	_dispatched[conditions["day"]] = true
	return {"ok":true,"start":walk["start"],"must_arrive_by":walk["must_arrive_by"],
		"work_end":walk["work_end"],"path":planned_route,"pose_unchanged":actor.global_position.is_equal_approx(origin)}

func wet_refusal(game: Node3D, site: Node3D, actor: Node3D, plan: Dictionary) -> Dictionary:
	if not _scope(game,site,actor) or not _valid_plan(plan):
		return _hold("wrong_actor_offline_authority_or_site")
	var weather: Dictionary = game.climate.conditions
	if weather.get("day")!=plan.get("day_index") or float(weather.get("rain",0.0))<.62 \
			or plan.get("weather")!="storm" or not site.needs_shelter() or site.select_activity(actor)!="shelter":
		return _hold("native_weather_does_not_authorize_shelter")
	for refusal: Variant in plan.get("unavailable",[]):
		if refusal is Dictionary and refusal.get("member_id")==ACTOR and refusal.get("kind")=="garden" \
				and refusal.get("reason")=="route_weather_or_window_unavailable" \
				and not departure(plan).get("ok",false):
			# Do not issue a movement command on rain: the stock controller
			# sees real conditions and must choose/collide/walk/seat by itself.
			var destination: Dictionary = site.choose_goal(actor,"shelter")
			var known := String(destination.get("id",""))
			if not known.begins_with(HOME+"_sofa") or not bool(destination.get("seat",false)):
				return _hold("native_indoor_seat_unavailable")
			var route := _measure_route(site,actor.global_position,destination["at"])
			if route.is_empty():
				return _hold("native_return_path_unavailable")
			return {"ok":true,"dispatch":false,"reason":refusal["reason"],"native_destination":known,
				"path":route,"native_budget_seconds":_back_budget}
	return _hold("missing_exact_weather_plan_refusal")

static func _scope(game: Node3D, site: Node3D, actor: Node3D) -> bool:
	if not is_instance_valid(game) or not is_instance_valid(site) or not is_instance_valid(actor) \
			or not game.inspection or game.world_save.enabled:
		return false
	var life: Node3D = game.rural_life
	return not game.products.lan.is_host() and game.products.lan.state not in ["connecting","connected","hosting"] \
		and not life._replica and not site._replica and site.nav_ready and site.site_id==SITE \
		and life.near_sites.get(SITE)==site and site.owns(actor) and life.resident_by_id(ACTOR)==actor \
		and actor.actor_id==ACTOR and actor.home_id==HOME and actor.household_id==FAMILY \
		and not site.startup_pending.has(ACTOR) and not life.driving_controlled(actor)

static func _valid_plan(plan: Dictionary) -> bool:
	return plan.get("ok")==true and plan.get("schema")==1 and plan.get("site_id")==SITE \
		and plan.get("household_id")==FAMILY and plan.get("home_id")==HOME \
		and plan.get("plans") is Dictionary and plan["plans"].get(ACTOR) is Array

static func _measure_route(site: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var route: Array[Vector3] = site.route_for(from,to)
	if route.is_empty() or route.size()>48:
		return {}
	var previous := from
	var total := 0.0
	for point: Vector3 in route:
		if not point.is_finite():
			return {}
		total += previous.distance_to(point)
		previous = point
	if not is_finite(total) or total<0.75 or total>21.0:
		return {}
	return {"waypoints":route.size(),"metres":total}

func _exact_script() -> bool:
	if not FileAccess.file_exists(PLANNER_PATH) or not ResourceLoader.exists(PLANNER_PATH):
		return false
	var bytes := FileAccess.get_file_as_bytes(PLANNER_PATH)
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA1)!=OK \
			or context.update(("blob %d"%bytes.size()).to_utf8_buffer())!=OK \
			or context.update(PackedByteArray([0]))!=OK or context.update(bytes)!=OK:
		return false
	if context.finish().hex_encode()!=PLANNER_BLOB:
		return false
	_planner = load(PLANNER_PATH)
	return _planner is GDScript

static func _hold(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}
