extends SceneTree
## Isolated domain fixture. Contains no scene boot, world or network test.
const Planner = preload("res://game/lr068_household_calendar.gd")
const PINNED_ROSTER := "res://assets/population/roster.v1.json"

var passed := 0
var failed := 0
var audited_plans := 0
var details: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL LR068 calendar: ",label)

func _request(household: Dictionary, day: int = 1, season: String = "autumn",
		weather: String = "clear", seed_number: int = 37071) -> Dictionary:
	var site: String = household["site_id"]
	var house: String = household["id"]
	var binding: Dictionary = household["home_binding"]
	var home: String = binding.get("home_id","fixture_unlinked")
	var locations: Array[Dictionary] = [
		{"id":home,"site_id":site,"kind":"home","outdoors":false,"household_id":house},
		{"id":"qa_yard","site_id":site,"kind":"yard","outdoors":true,"household_id":house},
		{"id":"qa_school","site_id":site,"kind":"school","outdoors":false},
		{"id":"qa_market","site_id":site,"kind":"market","outdoors":false},
		{"id":"qa_hall","site_id":site,"kind":"community","outdoors":false},
		{"id":"qa_care","site_id":site,"kind":"care","outdoors":true,"household_id":house},
	]
	var routes: Array[Dictionary] = []
	for sample: Array in [["qa_school",11],["qa_yard",4],["qa_hall",9],["qa_market",12],["qa_care",5]]:
		routes.append({"from":home,"to":sample[0],"minutes":sample[1],"sheltered":false,"minors_safe":true})
		# The one-way contract must be preserved: return deliberately differs
		# in street length for school and market.
		routes.append({"from":sample[0],"to":home,"minutes":int(sample[1])+int(sample[0] in ["qa_school","qa_market"]),
			"sheltered":false,"minors_safe":true})
	return {"household":household.duplicate(true),"day_index":day,"seed":seed_number,"weekday0":0,
		"season":season,"weather":weather,"sunrise_min":420,"sunset_min":1090,
		"locations":locations,"routes":routes,"care":[]}

func _plan(request: Dictionary) -> Dictionary:
	return Planner.new().plan_day(request)

func _kinds(plan: Dictionary, id: String, kind: String) -> Array:
	if not plan.get("ok",false) or not plan["plans"].has(id):
		return []
	var matches: Array = []
	for item: Dictionary in plan["plans"][id]:
		if item["kind"]==kind:
			matches.append(item)
	return matches

func _continuous(plan: Dictionary, request: Dictionary) -> bool:
	if not plan.get("ok",false):
		return false
	var home: String = plan["home_id"]
	var verified: Dictionary = {}
	for location: Dictionary in request.locations:
		verified[location.id] = location
	var known_edges: Dictionary = {}
	for route: Dictionary in request.routes:
		known_edges[String(route["from"])+"|"+String(route["to"])] = route
	for id in plan.plans:
		var place := home
		var cursor := 0
		for activity: Dictionary in plan.plans[id]:
			if activity.start!=cursor or activity.end<=activity.start or not verified.has(activity.place):
				return false
			if activity.kind in ["travel","escort"]:
				if activity.get("from")!=place:
					return false
				var key := place+"|"+String(activity.place)
				if not known_edges.has(key):
					return false
				var route: Dictionary = known_edges[key]
				var factor := (1.4 if plan.weather=="snow" else (1.2 if plan.weather=="rain" else 1.0)) \
					if not route.sheltered else 1.0
				if activity.end-activity.start!=ceili(float(route.minutes)*factor):
					return false
				if not route.sheltered and (activity.start<plan.sunrise_min or activity.end>plan.sunset_min):
					return false
				place = activity.place
			elif activity.place!=place:
				return false
			cursor = activity.end
		if cursor!=1440 or place!=home:
			return false
		audited_plans += 1
	return true

func _escort_match(plan: Dictionary, child: String, guardian: String) -> bool:
	var count := 0
	for walk: Dictionary in _kinds(plan,child,"travel"):
		if not walk.has("escort_key"):
			continue
		if walk.get("escort_member_id")!=guardian:
			return false
		var seen := false
		for paired: Dictionary in _kinds(plan,guardian,"escort"):
			if paired.start==walk.start and paired.end==walk.end and paired.place==walk.place \
					and paired["from"]==walk["from"] and paired.escort_key==walk.escort_key:
				seen = true
		if not seen:
			return false
		count += 1
	return count==2

func _job_site(input: Dictionary, role: String, name: String = "qa_job") -> void:
	var home: String = input.household.home_binding.home_id
	input.locations.append({"id":name,"site_id":input.household.site_id,
		"kind":"work","outdoors":false,"roles":[role]})
	input.routes.append({"from":home,"to":name,"minutes":14,"sheltered":false,"minors_safe":false})
	input.routes.append({"from":name,"to":home,"minutes":17,"sheltered":false,"minors_safe":false})

func _care(id: String, member: String, start: int, end: int, bundle: String = "") -> Dictionary:
	return {"id":id,"member_id":member,"place":"qa_care","start":start,"end":end,
		"bundle":id if bundle.is_empty() else bundle}

func _run() -> void:
	var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(PINNED_ROSTER))
	if not base is Dictionary or int(base.get("schema_version",0))!=1:
		_check(false,"exact roster fixture required")
		_finish()
		return
	var home_by_id: Dictionary = {}
	var total_people := 0
	for household: Dictionary in base.households:
		home_by_id[household.id] = household
		total_people += household.members.size()
	_check(home_by_id.size()==40 and total_people==159,"real #71 source roster is complete")
	var p023: Dictionary = home_by_id["household_p023"]
	_check(p023.home_binding.home_id=="bog_infill_03","consume real verified p023 home ID, do not fabricate anchor")
	var req := _request(p023)
	var raw_copy := req.duplicate(true)
	var first := _plan(req)
	_check(first.get("ok",false) and first.home_id=="bog_infill_03","p023 uses home and stable site")
	_check(first==_plan(raw_copy) and req==raw_copy,"same seed and inputs replay exactly, no input mutation")
	if not first.get("ok",false):
		_finish()
		return
	_check(_continuous(first,req),"p023 explicit complete half-open day, route continuity")
	_check(not _kinds(first,"p023_n01","garden").is_empty()
		and not _kinds(first,"p023_n02","school").is_empty() and not _kinds(first,"p023_n03","school").is_empty(),
		"elder gardener and both students retain author roles")
	_check(_escort_match(first,"p023_n03","p023_n01") and _kinds(first,"p023_n02","school").size()==1,
		"nine-year-old escorted both ways, verified adolescent route does not need escort")
	var sibling_req := _request(home_by_id["family_01"])
	var sibling := _plan(sibling_req)
	var c1: Array = _kinds(sibling,"family_01_n01","travel")
	var c2: Array = _kinds(sibling,"family_01_n02","travel")
	_check(c1.size()>=2 and c2.size()>=2 and c1[0].get("escort_key","none") == c2[0].get("escort_key","different"),
		"two children may share one existing guardian trip instead of double booking")
	var no_guard := _request(p023)
	no_guard.household.family_edges.clear()
	var safe := _plan(no_guard)
	_check(_kinds(safe,"p023_n03","school").is_empty() and _kinds(safe,"p023_n03","home_study").size()==1,
		"unknown guardian does not send child outside alone or invent school attendance")
	var unsafe := _request(p023)
	unsafe.routes[0]["minors_safe"] = false
	var stayed := _plan(unsafe)
	_check(_kinds(stayed,"p023_n02","school").is_empty() and _kinds(stayed,"p023_n03","school").is_empty(),
		"adolescents and escorted children still need caller-confirmed youth-safe paths")
	var incomplete := _request(p023)
	incomplete.routes.remove_at(1)
	_check(_kinds(_plan(incomplete),"p023_n02","school").is_empty(),"one-way path cannot return by implication")
	var severe := _request(p023,1,"winter","storm")
	severe.sunrise_min = 490
	severe.sunset_min = 1010
	var blizzard := _plan(severe)
	_check(_continuous(blizzard,severe) and _kinds(blizzard,"p023_n03","travel").is_empty()
		and _kinds(blizzard,"p023_n01","garden").is_empty(),"storm respects sheltered itinerary and home fallback")
	var rain := _request(p023,1,"autumn","rain")
	var rainy := _plan(rain)
	var rainy_legs: Array = _kinds(rainy,"p023_n02","travel")
	_check(_continuous(rainy,rain) and not rainy_legs.is_empty() and rainy_legs[0].end-rainy_legs[0].start==14,
		"rain alters known travel time instead of leaving old arrival windows")
	var summer := _request(p023,1,"summer","clear")
	var winter := _request(p023,1,"winter","clear")
	var then := _kinds(_plan(summer),"p023_n02","school")
	var now := _kinds(_plan(winter),"p023_n02","school")
	_check(then.size()==1 and now.size()==1 and then[0].start!=now[0].start,
		"season actually shifts the same member's timing")
	var employment := _request(home_by_id["family_01"],2)
	_job_site(employment,"orchard_work")
	var employed := _plan(employment)
	var paid: Array = _kinds(employed,"navruz","work")
	_check(paid.size()==1 and paid[0].place=="qa_job" and _kinds(employed,"family_01_n02","work").is_empty()
		and _continuous(employed,employment),"adult role uses caller job place; child has no employment")
	var no_job := _plan(_request(home_by_id["family_01"],2))
	_check(_kinds(no_job,"navruz","work").is_empty(),"no fabricated workplace when role destination unavailable")
	var care_req := _request(p023,6)
	care_req.care = [_care("morning","p023_n01",490,505),_care("noon","p023_n01",770,785),
		_care("evening","p023_n01",1010,1025)]
	var cared := _plan(care_req)
	_check(_continuous(cared,care_req) and cared.care.planned_ids==["morning","noon","evening"]
		and cared.care.rejected.is_empty() and cared.care.executed==false,"three supplied care rounds, not executed")
	_check(_kinds(cared,"p023_n02","school").is_empty() and _kinds(cared,"p023_n03","school").is_empty(),
		"weekend schooling differs from weekday")
	var invalid_bundle := _request(p023,6)
	invalid_bundle.care = [_care("out","p023_n01",500,510,"pasture_pair"),
		_care("back","p023_n01",1089,1098,"pasture_pair"),_care("youth","p023_n02",650,660)]
	var not_cared := _plan(invalid_bundle)
	_check(not_cared.care.planned_ids.is_empty() and not_cared.care.rejected.size()==3
		and _kinds(not_cared,"p023_n01","care").is_empty(),"unsafe pickup invalidates whole pasture-style input bundle; minors refused")
	var overlap := _request(p023,6)
	overlap.care = [_care("a","p023_n01",500,510),_care("b","p023_n01",518,528)]
	var rejected := _plan(overlap)
	_check(rejected.care.planned_ids==["a"] and rejected.care.rejected[0].reason=="care_time_or_travel_conflict",
		"care time conflict includes round-trip walking even when task intervals do not touch")
	var cancel := _request(p023,6,"summer","heat")
	cancel.care = [_care("midday","p023_n01",820,830)]
	var hot_day := _plan(cancel)
	_check(hot_day.care.planned_ids.is_empty() and hot_day.care.rejected.size()==1,"heat restriction prevents midday outdoor duty")
	var no_place := _request(p023,6)
	var unverified := _care("unknown","p023_n01",580,595)
	unverified.place = "made_up_shelter"
	no_place.care = [unverified]
	_check(_plan(no_place).care.rejected[0].reason=="care_location_not_verified","no inferred pen or place")
	var options: Dictionary = {}
	var different_day := false
	var different_seed := false
	var summaries: Array[Dictionary] = []
	for day in range(7):
		var each := _request(p023,day)
		var change := _plan(each)
		_check(_continuous(change,each),"civil day has continuous timeline "+str(day))
		different_day = different_day or change.plans != first.plans
		different_seed = different_seed or change.plans != _plan(_request(p023,day,"autumn","clear",37072)).plans
		var list: Array[String] = []
		for a: Dictionary in change.plans["p023_n01"]:
			if a.kind in ["errand","visit","rest","home_task"]:
				list.append(a.kind)
				options[a.kind] = true
		summaries.append({"day":day,"school_trip":_kinds(change,"p023_n03","school").size()==1,
			"elder_optional":list})
	_check(different_day and different_seed and options.size()>=3,"day, seed and ordered free-time choices vary")
	var reordered := _request(p023,6)
	reordered.care = care_req.care.duplicate(true)
	reordered.care.reverse()
	reordered.locations.reverse()
	reordered.routes.reverse()
	reordered.household.members.reverse()
	reordered.household.family_edges.reverse()
	_check(_plan(reordered)==cared,"reordered records never change same day's decisions")
	var corrupted := req.duplicate(true)
	corrupted.day_index = 2.25
	_check(not _plan(corrupted).ok,"fractional day rejected")
	corrupted = req.duplicate(true)
	corrupted.routes.append(corrupted.routes[0].duplicate(true))
	_check(not _plan(corrupted).ok,"ambiguous duplicate directional edge rejected")
	corrupted = req.duplicate(true)
	corrupted.locations[1].household_id = "another_home"
	_check(not _plan(corrupted).ok,"never use another family's private property")
	corrupted = req.duplicate(true)
	corrupted.household.members[-1].day_role = "mechanic"
	corrupted.household.members[-1].routine = "paid_day"
	_check(not _plan(corrupted).ok,"age/role contradiction is rejected before any schedule")
	var linked := 0
	var unplaced := 0
	for household: Dictionary in base.households:
		var input := _request(household)
		var result := _plan(input)
		if household.home_binding.state=="existing_home":
			linked += int(_continuous(result,input))
		else:
			unplaced += int(not result.ok and result.error=="unlinked_home" and result.plans.is_empty())
	_check(linked==12 and unplaced==28,"12 actual bindings accepted, 28 unplaced blocked without fallback")
	details = {"linked":linked,"unplaced":unplaced,"roster_members":total_people,
		"p023_week":summaries,"care_rounds":cared.care.planned_ids,"blocked_bundle":not_cared.care.rejected,
		"verified_actor_days":audited_plans}
	_finish()

func _finish() -> void:
	print("LR068_HOUSEHOLD_CALENDAR ",JSON.stringify({"passed":passed,"failed":failed,"details":details}))
	quit(0 if failed==0 else 1)
