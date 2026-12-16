extends SceneTree
## Supply the independently pinned #75 planner + #61 inventory in the
## disposable fixture tree. Missing prerequisites fail, never skip.
const Bridge = preload("res://game/livestock_planning/calendar_bridge.gd")
const Calendar = preload("res://game/lr068_household_calendar.gd")
const HUSBANDRY := "res://game/livestock_planning/husbandry_planner.gd"
const ROSTER := "res://assets/population/roster.v1.json"
const INVENTORY := "res://assets/livestock/lr060_inventory.v1.json"

var _husbandry: Variant
var _people: Dictionary = {}
var _owners: Dictionary = {}
var _passed := 0
var _failed := 0
var _stats: Dictionary = {"days":[]}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, name: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL LR068 bridge: ",name)

func _setup() -> bool:
	if not ResourceLoader.exists(HUSBANDRY) or not FileAccess.file_exists(ROSTER) or not FileAccess.file_exists(INVENTORY):
		return false
	_husbandry = load(HUSBANDRY)
	var roster: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROSTER))
	var inventory: Variant = JSON.parse_string(FileAccess.get_file_as_string(INVENTORY))
	if not _husbandry is GDScript or not roster is Dictionary or not inventory is Dictionary:
		return false
	for row: Dictionary in roster["households"]:
		_people[row["id"]] = row
	for row: Dictionary in inventory["households"]:
		_owners[row["household_id"]] = row
	return _people.size()==40 and _owners.size()==12

func _calendar(request: Dictionary) -> Dictionary:
	return Calendar.new().plan_day(request)

func _plan(inventory: Dictionary, context: Dictionary, previous: Dictionary) -> Dictionary:
	return _husbandry.plan_day(inventory,context,previous)

func _confirm(plan: Dictionary, ids: Array) -> Dictionary:
	return _husbandry.confirm_simulated_day(plan,ids)

func _fixture(id: String, day: int, calendar_weather: String, husbandry_weather: String,
		previous: Dictionary = {}) -> Dictionary:
	var house: Dictionary = _people[id].duplicate(true)
	var owner: Dictionary = _owners[id].duplicate(true)
	var site: String = house["site_id"]
	var home: String = house["home_binding"]["home_id"]
	var locations: Array[Dictionary] = [
		{"id":home,"site_id":site,"kind":"home","outdoors":false,"household_id":id}]
	var routes: Array[Dictionary] = []
	var facility_places: Dictionary = {}
	var facility_inputs: Dictionary = {}
	for group: Dictionary in owner["groups"]:
		var gid: String = group["id"]
		var shelter := gid+"_test_shelter"
		var yard := gid+"_test_yard"
		# All supplies and outdoor verification are explicit fictional test
		# inputs. This does not mark planned #61 capacity built or staffed.
		locations.append({"id":shelter,"site_id":site,"kind":"care","outdoors":false,"household_id":id})
		locations.append({"id":yard,"site_id":site,"kind":"care","outdoors":true,"household_id":id})
		routes.append({"from":home,"to":shelter,"minutes":2,"sheltered":true,"minors_safe":false})
		routes.append({"from":shelter,"to":home,"minutes":2,"sheltered":true,"minors_safe":false})
		routes.append({"from":shelter,"to":yard,"minutes":4,"sheltered":false,"minors_safe":false})
		routes.append({"from":yard,"to":shelter,"minutes":5,"sheltered":false,"minors_safe":false})
		facility_places[gid] = {"inventory_shelter_id":group["shelter"]["id"],
			"shelter_location":shelter,"yard_location":yard}
		facility_inputs[gid] = {"shelter_water_continuous":true,"dry_shelter":true,"weather_safe_refuge":true,
			"shelter_feed_ready":true,"shelter_capacity":int(group["shelter"]["capacity"]),"home_access_min":2,
			"age_separated_feed":true,"yard_available":true,"safe_bounded_route":true,"yard_water_continuous":true,
			"yard_shade_and_refuge":true,"route_water_continuous":true,"dependent_safe_yard":true,
			"rain_safe_footing":true,"to_yard_min":4,"from_yard_min":5}
	var request := {"household":house,"day_index":day,"weekday0":0,"seed":829733,"season":"spring",
		"weather":calendar_weather,"sunrise_min":360,"sunset_min":1158,
		"locations":locations,"routes":routes,"care":[]}
	return {"request":request,"owner":owner,"environment":{"facility_inputs":facility_inputs,
		"facility_places":facility_places,"forecast":[{"start":0,"end":1440,"code":husbandry_weather}],
		"previous_simulation":previous.duplicate(true)}}

func _stage(bridge: Bridge, input: Dictionary, calendar_override: Callable = Callable()) -> Dictionary:
	var use_calendar: Callable = calendar_override if calendar_override.is_valid() else _calendar
	return bridge.stage_day(input["request"],input["owner"],input["environment"],use_calendar,_plan)

func _observed(offer: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if offer.get("status")!="simulation_plan_ready":
		return events
	for step: Dictionary in offer["plans"][offer["caretaker_id"]]:
		if not step.get("receipt","").is_empty():
			# Only this explicitly simulated fixture does this step; real
			# callers must capture actual simulation events independently.
			events.append({"kind":"observed_simulated_care","simulation_only":true,
				"receipt":step["receipt"],"household_id":offer["household_id"],"caretaker_id":offer["caretaker_id"],
				"day":offer["day"],"group_id":step["group_id"],"phase":step["phase"],"from":step["from"],
				"place":step["place"],"start":step["start"],"end":step["end"]})
	return events

func _chronology(offer: Dictionary, input: Dictionary) -> bool:
	if offer.get("status")!="simulation_plan_ready" or offer.get("executed")!=false \
			or offer.has("state_candidate"):
		return false
	var truth: Dictionary = input["request"]["household"]
	var home: String = truth["home_binding"]["home_id"]
	var location := home
	var clock := 0
	var calls := 0
	var edges := {}
	for route: Dictionary in input["request"]["routes"]:
		edges[String(route["from"])+"|"+String(route["to"])] = route["minutes"]
	for item: Dictionary in offer["plans"][offer["caretaker_id"]]:
		if item["start"]!=clock or item["end"]<=clock or item["kind"] in ["care","travel","escort"]:
			# Fixture does not give the caretaker any non-care trips. Stock
			# care reservations must be replaced by the actual itinerary.
			return false
		clock = int(item["end"])
		if item["kind"]=="care_travel":
			if item["from"]!=location:
				return false
			var link := location+"|"+String(item["place"])
			if not edges.has(link) or clock-int(item["start"])!=int(edges[link]):
				return false
			location = item["place"]
		elif item["place"]!=location:
			return false
		if not item.get("receipt","").is_empty():
			calls += 1
	return clock==1440 and location==home and calls==offer["required_receipts"].size()

func _run() -> void:
	if not _setup():
		_check(false,"exact both planners, roster and inventory must be present")
		_finish()
		return
	var bridge := Bridge.new()
	var last: Dictionary = {}
	var fresh: Dictionary = {}
	var ready: Dictionary = {}
	for i in 3:
		var day := 210+i
		var fixture := _fixture("household_p023",day,["snow","storm","clear"][i],
			["snow","heavy_rain","clear"][i],last)
		var unchanged := fixture.duplicate(true)
		var offer := _stage(bridge,fixture)
		_check(offer.get("status")=="simulation_plan_ready","two real planners converge on day "+str(day))
		if offer.get("status")!="simulation_plan_ready":
			_stats["failure"] = offer.duplicate(true)
			_finish()
			return
		_check(_chronology(offer,fixture),"complete exact directional itinerary on day "+str(day))
		_check(fixture==unchanged and _stage(Bridge.new(),fixture)==offer,
			"success replay stable, supplied game data untouched on day "+str(day))
		_check(offer["plans"].size()==3 and offer["caretaker_id"]=="p023_n01" and offer["household_id"]=="household_p023",
			"reviewed registry permits p023 without remapping caretaker or children")
		var events := _observed(offer)
		_check(events.size()==(5 if i==2 else 3)
			and offer["animal_intents"][0]["day_disposition"]==("graze" if i==2 else "shelter_feed"),
			"three sheltered rounds or five including turnout and return")
		_check(bridge.confirm_simulated_day(offer["required_receipts"],_confirm).get("status")=="blocked",
			"reservation IDs by themselves are not simulated observations")
		var short := events.duplicate(true)
		short.pop_back()
		_check(bridge.confirm_simulated_day(short,_confirm).get("reason")=="observed_receipts_incomplete",
			"incomplete observations never advance next day")
		var changed := events.duplicate(true)
		changed[0]["place"] = "unverified_place"
		_check(bridge.confirm_simulated_day(changed,_confirm).get("reason")=="observed_receipt_mismatch",
			"wrong location does not acknowledge a genuine receipt ID")
		var response := bridge.confirm_simulated_day(events,_confirm)
		_check(response.get("status")=="simulated_day_acknowledged" and response.get("persisted")==false
			and response["state_candidate"]["day"]==day,"only matched observed simulation emits the exact day candidate")
		if response.get("status")!="simulated_day_acknowledged":
			_finish()
			return
		last = response["state_candidate"]
		_check(bridge.confirm_simulated_day(events,_confirm).get("reason")=="no_pending_simulated_day",
			"consumed issued simulation cannot replay")
		_stats["days"].append({"day":day,"mode":offer["animal_intents"][0]["day_disposition"],
			"reservations":offer["reservation_ids"].size(),"observations":events.size()})
		if i==2:
			fresh = fixture
			ready = offer
	var has_escort_out := false
	var has_escort_in := false
	for step: Dictionary in ready["plans"]["p023_n01"]:
		if step.get("phase")=="escort_out":
			has_escort_out = step["from"].ends_with("_test_shelter") and step["place"].ends_with("_test_yard")
		elif step.get("phase")=="escort_in":
			has_escort_in = step["from"].ends_with("_test_yard") and step["place"].ends_with("_test_shelter")
	_check(has_escort_out and has_escort_in,"both actual escort legs survive, with non-home route anchors")
	var bad := fresh.duplicate(true)
	bad["request"]["routes"].remove_at(2)
	var no_route := _stage(bridge,bad)
	_check(no_route.get("reason")=="route_or_husbandry_contract_refused" and no_route.get("plans")=={},
		"indirect route not forged from upstream safe flag; entire day refused")
	bad = fresh.duplicate(true)
	bad["request"]["routes"][3]["minutes"] = 4
	_check(_stage(bridge,bad).get("reason")=="route_or_husbandry_contract_refused",
		"directional 5-minute return cannot be silently changed to 4")
	bad = fresh.duplicate(true)
	var g: String = bad["owner"]["groups"][0]["id"]
	bad["environment"]["facility_inputs"][g]["shelter_water_continuous"] = false
	var dry := _stage(bridge,bad)
	_check(dry.get("reason")=="husbandry_blocked" and dry.get("upstream_reason")=="shelter_water_unverified",
		"real upstream supports holding when supplies are not verified")
	bad = fresh.duplicate(true)
	bad["environment"]["facility_places"][g]["inventory_shelter_id"] = "substitute"
	_check(_stage(bridge,bad).get("reason")=="unverified_facility_mapping",
		"no substitution of foreign shelter alias")
	bad = fresh.duplicate(true)
	bad["request"]["household"]["home_binding"]["state"] = "awaiting_placement"
	_check(_stage(bridge,bad).get("reason")=="unlinked_household_or_invalid_caretaker",
		"inventory never conjures home placement")
	bad = fresh.duplicate(true)
	bad["owner"]["caretaker_id"] = "p023_n02"
	_check(_stage(bridge,bad).get("reason")=="unlinked_household_or_invalid_caretaker",
		"calendar never permits a minor to accept adult livestock duty")
	bad = fresh.duplicate(true)
	bad["request"]["care"] = [{"id":"already_admitted_external_input"}]
	_check(_stage(bridge,bad).get("reason")=="calendar_already_has_care",
		"existing unrelated calendar care is never replaced")
	var deny_calendar := func(request: Dictionary)->Dictionary:
		var result := _calendar(request)
		if not request.get("care",[]).is_empty():
			# Explicit negative control: keep real baseline but alter one
			# admitted reservation part. No successful data is mutated.
			var person: String = fresh["owner"]["caretaker_id"]
			for item: Dictionary in result["plans"][person]:
				if item.get("kind")=="care":
					item["start"] += 1
					break
		return result
	_check(_stage(bridge,fresh,deny_calendar).get("reason")=="calendar_reservation_or_travel_mismatch",
		"calendar offer cannot shorten or shift any part of protected duty")
	_check(bridge.confirm_simulated_day(_observed(ready),_confirm).get("reason")=="no_pending_simulated_day",
		"blocked offer clears prior day and cannot acknowledge stale observations")
	var another := _fixture("bog_family_01",220,"clear","clear")
	var mix := _stage(bridge,another)
	_check(_chronology(mix,another) and mix["animal_intents"].size()==2 and mix["caretaker_id"]=="bog_mavluda",
		"nonoverlapping cattle-and-companion itinerary through real authored second household")
	var companion := ""
	for group: Dictionary in mix.get("animal_intents",[]):
		if group["species"]=="dog":
			companion = group["day_disposition"]
	_check(companion=="shelter_feed","no proposed dog in the pasture")
	var bad_receipts := _observed(mix)
	if bad_receipts.size()>1:
		bad_receipts[-1] = bad_receipts[0].duplicate(true)
	_check(bridge.confirm_simulated_day(bad_receipts,_confirm).get("reason")=="unissued_or_duplicate_receipt",
		"duplicate receipt cannot replace another matched observation")
	_finish()

func _finish() -> void:
	print("LR068_CALENDAR_BRIDGE ",JSON.stringify({"passed":_passed,"failed":_failed,"samples":_stats}))
	quit(0 if _failed==0 else 1)
