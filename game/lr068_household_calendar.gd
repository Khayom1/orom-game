extends RefCounted
## Offline deterministic day planner for one verified, home-linked household.
## It returns intentions only. No routing, clocks, state writing, NPC or animals.
const SEASONS := ["spring","summer","autumn","winter"]
const WEATHER := ["clear","rain","heat","snow","storm"]
const STAGES := ["child","adolescent","adult","elder"]
const PLACE_KINDS := ["home","yard","school","work","market","community","care"]
const JOBS := ["orchard_work","shop_work","woodwork","health_service","mechanic",
	"teaching","baker","tea_service","food_processing","tailoring","water_service",
	"transport","minibus_service","clinic_admin","phone_repair","cold_storage"]

var _day := 0
var _seed := 0
var _weekday := 0
var _sunrise := 0
var _sunset := 0
var _season := ""
var _weather := ""
var _home := ""
var _home_key := ""
var _site := ""
var _places: Dictionary = {}
var _routes: Dictionary = {}
var _members: Dictionary = {}
var _people: Array[String] = []
var _edges: Array = []
var _slots: Dictionary = {}
var _escorts: Dictionary = {}
var _unavailable: Array[Dictionary] = []

func plan_day(request: Dictionary) -> Dictionary:
	var error := _setup(request)
	if not error.is_empty():
		return {"ok":false,"error":error,"plans":{}}
	for id in _people:
		var elder: bool = _members[id]["life_stage"] == "elder"
		var youth: bool = _members[id]["age_years"] < 18
		var wake := (426 if youth else (425 if elder else 400)) + _pick(17,id+"wake")
		var bed := (1235 if youth else (1260 if elder else 1320)) + _pick(21,id+"sleep")
		_slots[id] = [_at_home("sleep",0,wake),_at_home("sleep",bed,1440)]
	for id in _people:
		_plan_work(id)
	_plan_school()
	var care: Dictionary = _plan_care(request.get("care",[]))
	for id in _people:
		_plan_free_time(id)
	var plans: Dictionary = {}
	for id in _people:
		plans[id] = _emit_timeline(id)
	return {"ok":true,"schema":1,"site_id":_site,"household_id":_home_key,"home_id":_home,
		"day_index":_day,"weekday":_weekday,"seed":_seed,"season":_season,"weather":_weather,
		"sunrise_min":_sunrise,"sunset_min":_sunset,"plans":plans,"care":care,"unavailable":_unavailable}

func _setup(request: Dictionary) -> String:
	_places = {}
	_routes = {}
	_members = {}
	_people = []
	_edges = []
	_slots = {}
	_escorts = {}
	_unavailable = []
	if not _whole(request.get("day_index"),0,2000000) or not _whole(request.get("seed"),0,2147483647) \
			or not _whole(request.get("weekday0"),0,6):
		return "invalid_day_seed_or_epoch"
	if request.get("season") not in SEASONS or request.get("weather") not in WEATHER:
		return "invalid_season_or_weather"
	if not _whole(request.get("sunrise_min"),0,1439) or not _whole(request.get("sunset_min"),1,1440):
		return "invalid_daylight"
	_sunrise = int(request["sunrise_min"])
	_sunset = int(request["sunset_min"])
	if _sunset-_sunrise < 240:
		return "invalid_daylight"
	_day = int(request["day_index"])
	_seed = int(request["seed"])
	_weekday = (_day+int(request["weekday0"]))%7
	_season = String(request["season"])
	_weather = String(request["weather"])
	var raw: Variant = request.get("household")
	if not raw is Dictionary or not _id(raw.get("id")) or not _id(raw.get("site_id")):
		return "invalid_household"
	_home_key = String(raw["id"])
	_site = String(raw["site_id"])
	var binding: Variant = raw.get("home_binding")
	if not binding is Dictionary or binding.get("state") != "existing_home" or not _id(binding.get("home_id")):
		return "unlinked_home"
	_home = String(binding["home_id"])
	var people: Variant = raw.get("members")
	if not people is Array or people.is_empty() or people.size()>6:
		return "invalid_roster"
	for person in people:
		if not _member(person) or _members.has(person["id"]):
			return "invalid_or_duplicate_member"
		var id: String = person["id"]
		_people.append(id)
		_members[id] = person
	_people.sort()
	var edges: Variant = raw.get("family_edges",[])
	if not edges is Array or edges.size()>32:
		return "invalid_family_edges"
	for edge in edges:
		if not edge is Array or edge.size()!=3 or not _id(edge[0]) or not _id(edge[1]) or not _id(edge[2]) \
				or not _members.has(edge[1]) or not _members.has(edge[2]) or edge[1]==edge[2]:
			return "invalid_family_edges"
		if edge[0] in ["parent_of","grandparent_of","guardian_of"]:
			_edges.append([edge[1],edge[2]])
	var locations: Variant = request.get("locations")
	if not locations is Array or locations.is_empty() or locations.size()>24:
		return "invalid_location_inventory"
	for place in locations:
		if not place is Dictionary or not _id(place.get("id")) or place.get("site_id") != _site \
				or place.get("kind") not in PLACE_KINDS or typeof(place.get("outdoors")) != TYPE_BOOL:
			return "invalid_location"
		if _places.has(place["id"]):
			return "duplicate_location"
		if place["kind"] in ["home","yard","care"] and place.get("household_id") != _home_key:
			return "other_household_private_location"
		if place["kind"] == "home" and (place["id"] != _home or place["outdoors"]):
			return "invalid_home_location"
		var roles: Variant = place.get("roles",[])
		if not roles is Array or roles.size()>JOBS.size():
			return "invalid_location_roles"
		for role in roles:
			if role not in JOBS:
				return "invalid_location_roles"
		_places[place["id"]] = place
	if not _places.has(_home) or _places[_home]["kind"] != "home":
		return "verified_home_location_required"
	var routes: Variant = request.get("routes",[])
	if not routes is Array or routes.size()>96:
		return "invalid_routes"
	for route in routes:
		if not route is Dictionary or not _id(route.get("from")) or not _id(route.get("to")) \
				or not _places.has(route["from"]) or not _places.has(route["to"]) or route["from"]==route["to"] \
				or not _whole(route.get("minutes"),1,90) or typeof(route.get("sheltered"))!=TYPE_BOOL \
				or typeof(route.get("minors_safe"))!=TYPE_BOOL:
			return "invalid_route"
		var key: String = route["from"]+"|"+route["to"]
		if _routes.has(key):
			return "duplicate_route"
		_routes[key] = route
	if not _valid_care(request.get("care",[])):
		return "invalid_or_duplicate_care"
	return ""

static func _whole(value: Variant, lo: int, hi: int) -> bool:
	# JSON numbers enter GDScript as floats. Fractional/nonfinite values
	# must not silently round to a schedule; integral JSON numbers may pass.
	if typeof(value) not in [TYPE_INT,TYPE_FLOAT]:
		return false
	return is_finite(float(value)) and value>=lo and value<=hi and floorf(float(value))==float(value)

static func _id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length()>56:
		return false
	for i in value.length():
		var c: int = value.unicode_at(i)
		if (c<97 or c>122) and (c<48 or c>57) and c!=95 and c!=45:
			return false
	return true

static func _member(person: Variant) -> bool:
	if not person is Dictionary or not _id(person.get("id")) or not _whole(person.get("age_years"),6,110) \
			or person.get("life_stage") not in STAGES:
		return false
	var age := int(person["age_years"])
	var stage := "child" if age<12 else ("adolescent" if age<18 else ("adult" if age<65 else "elder"))
	if person["life_stage"]!=stage:
		return false
	var role: Variant = person.get("day_role")
	var routine: Variant = person.get("routine")
	if age<18:
		return role=="study" and routine in ["school_am","school_pm"]
	if role=="gardening":
		return routine=="garden"
	if role=="retired":
		return stage=="elder" and routine=="retired"
	return stage=="adult" and role in JOBS and routine in ["paid_early","paid_day"]

static func _valid_care(care: Variant) -> bool:
	if not care is Array or care.size()>24:
		return false
	var ids: Dictionary = {}
	for block in care:
		if not block is Dictionary or not _id(block.get("id")) or not _id(block.get("place")) \
				or not _id(block.get("member_id")) or not _whole(block.get("start"),0,1439) \
				or not _whole(block.get("end"),1,1440) or block["end"]<=block["start"] \
				or not _id(block.get("bundle",block["id"])):
			return false
		if ids.has(block["id"]):
			return false
		ids[block["id"]] = true
	return true

func _pick(n: int, salt: String) -> int:
	# Repeatable across scene reloads, wall clock and input order. Day is in
	# the final rotation, so adjacent days get different slots within a set.
	var mix := (_seed+31)%2147483629
	for i in salt.length():
		mix = (mix*131+salt.unicode_at(i))%2147483629
	return (mix+(_day*17)%2147483629)%n

func _season_shift() -> int:
	return 24 if _season=="winter" else (-15 if _season=="summer" else 0)

func _place(kind: String, role: String = "") -> String:
	var ids := _places.keys()
	ids.sort()
	for id in ids:
		var place: Dictionary = _places[id]
		if place["kind"]==kind and (role.is_empty() or role in place.get("roles",[])):
			return String(id)
	return ""

func _plan_work(id: String) -> void:
	var person: Dictionary = _members[id]
	var role: String = person["day_role"]
	if role=="study" or role=="retired":
		return
	if _weekday>=5 and (role not in ["health_service","baker","water_service","shop_work"] \
			or _weekday==6 or _pick(2,id+"saturday")==0):
		return
	var kind := "garden" if role=="gardening" else "work"
	var place := _place("yard") if kind=="garden" else _place("work",role)
	if place.is_empty():
		_unavailable.append({"member_id":id,"kind":kind,"reason":"place_unavailable"})
		return
	var early: bool = person["routine"]=="paid_early"
	var start := (461 if early else (541 if kind=="garden" else 532)) + _season_shift() + _pick(19,id+"work")
	# Outdoor shifts extend no farther than the caller's known daylight;
	# shifts are modeled game intentions, not actual employment timetables.
	var end := start+(110+_pick(19,id+"garden") if kind=="garden" else 355+_pick(35,id+"shift"))
	if _places[place]["outdoors"]:
		start = maxi(start,_sunrise+32)
		end = mini(end,_sunset-35)
	if end-start < (35 if kind=="garden" else 120) or not _try_slot(id,_outing(place,kind,start,end,false)):
		_unavailable.append({"member_id":id,"kind":kind,"reason":"route_weather_or_window_unavailable"})

func _plan_school() -> void:
	if _weekday>=5:
		return
	var school := _place("school")
	for id in _people:
		if _members[id]["day_role"]!="study":
			continue
		var minor := true
		var child: bool = _members[id]["life_stage"]=="child"
		var start := (472 if _members[id]["routine"]=="school_am" else 713)+_season_shift()+_pick(11,_home_key+"lessons")
		start = maxi(start,_sunrise+35)
		var end := mini(start+251,_sunset-40)
		var learn := _outing(school,"school",start,end,minor) if end-start>=185 else {}
		var success := false
		if not learn.is_empty():
			if child:
				success = _offer_escort(id,learn,school,start,end)
			else:
				success = _try_slot(id,learn)
		if not success:
			_unavailable.append({"member_id":id,"kind":"school",
				"reason":"escort_or_safe_route_unavailable" if child else "safe_route_or_window_unavailable"})
			var home_start := 589+_pick(19,id+"home_study")
			_try_slot(id,_at_home("home_study",home_start,home_start+53))

func _offer_escort(id: String, learn: Dictionary, school: String, start: int, end: int) -> bool:
	if not _fits(_slots[id],[learn]):
		return false
	for guardian in _people:
		if _members[guardian]["age_years"] < 18 or not [guardian,id] in _edges:
			continue
		var key := "%s:%s:%d:%d"%[guardian,school,start,end]
		if not _escorts.has(key):
			# Child follows the matching adult outbound/inbound walk. The
			# adult also has a real return after dropoff and a pickup walk.
			var out_time: int = learn["parts"][0]["end"]-learn["parts"][0]["start"]
			var return_time: int = learn["parts"][-1]["end"]-learn["parts"][-1]["start"]
			var drop := _escort_slot(school,start-out_time,start,return_time,key,"dropoff")
			var collect := _escort_slot(school,end-out_time,end,return_time,key,"pickup")
			if drop.is_empty() or collect.is_empty() or not _fits(_slots[guardian],[drop,collect]):
				continue
			_slots[guardian].append(drop)
			_slots[guardian].append(collect)
			_escorts[key] = true
		for part in learn["parts"]:
			if part["kind"]=="travel":
				part["escort_key"] = key
				part["escort_member_id"] = guardian
		_slots[id].append(learn)
		return true
	return false

func _escort_slot(place: String, depart: int, gate: int, back: int, key: String, trip: String) -> Dictionary:
	if not _allowed_walk(_home,place,depart,gate) or not _allowed_walk(place,_home,gate,gate+back):
		return {}
	return {"start":depart,"end":gate+back,"parts":[
		{"kind":"escort","from":_home,"place":place,"start":depart,"end":gate,"escort_key":key,"trip":trip},
		{"kind":"escort","from":place,"place":_home,"start":gate,"end":gate+back,"escort_key":key,"trip":trip}]}

func _plan_care(care: Array) -> Dictionary:
	var by_group: Dictionary = {}
	for block: Dictionary in care:
		var key: String = block.get("bundle",block["id"])
		if not by_group.has(key):
			by_group[key] = []
		by_group[key].append(block)
	var groups := by_group.keys()
	groups.sort_custom(func(a: String,b: String)->bool:
		var first := _care_first(by_group[a])
		var second := _care_first(by_group[b])
		return first < second if first!=second else a<b)
	var confirmed: Array[String] = []
	var rejected: Array[Dictionary] = []
	for key in groups:
		var batch: Array = by_group[key]
		batch.sort_custom(func(a: Dictionary,b: Dictionary)->bool:
			return a["start"]<b["start"] if a["start"]!=b["start"] else a["id"]<b["id"])
		var pending: Dictionary = {}
		var fail := ""
		for block: Dictionary in batch:
			var who: String = block["member_id"]
			var place: String = block["place"]
			if not _members.has(who) or _members[who]["age_years"]<18:
				fail = "adult_caregiver_required"
				break
			if not _places.has(place) or _places[place]["kind"]!="care":
				fail = "care_location_not_verified"
				break
			var activity := _outing(place,"care",int(block["start"]),int(block["end"]),false)
			if activity.is_empty():
				fail = "care_route_weather_or_daylight"
				break
			if not pending.has(who):
				pending[who] = []
			if not _fits(_slots[who]+pending[who],[activity]):
				fail = "care_time_or_travel_conflict"
				break
			for part in activity["parts"]:
				part["care_id"] = block["id"]
				part["care_bundle"] = key
			pending[who].append(activity)
		if not fail.is_empty():
			for block: Dictionary in batch:
				rejected.append({"id":block["id"],"bundle":key,"reason":fail})
			continue
		for who in pending:
			_slots[who].append_array(pending[who])
		for block: Dictionary in batch:
			confirmed.append(block["id"])
	return {"planned_ids":confirmed,"rejected":rejected,"executed":false}

static func _care_first(group: Array) -> int:
	var first := 1440
	for block in group:
		first = mini(first,int(block["start"]))
	return first

func _plan_free_time(id: String) -> void:
	var minor: bool = _members[id]["age_years"]<18
	var child: bool = _members[id]["life_stage"]=="child"
	var start := 963 + _pick(29,id+"optional_start")
	# The conditional creates an untyped Array even though both literals
	# contain only trusted strings. Assign the selected element as String.
	var choices: Array = ["play","reading","family"] if minor else ["errand","visit","rest"]
	var choice: String = choices[_pick(choices.size(),id+"optional_kind:"+_season)]
	if choice in ["errand","visit"] and not child:
		var place := _place("market") if choice=="errand" else _place("community")
		var away := _outing(place,choice,start,start+22+_pick(30,id+"duration"),minor)
		if _try_slot(id,away):
			return
	if choice=="play" and not _place("yard").is_empty():
		var outside := _outing(_place("yard"),"play",start,start+30,minor)
		if _try_slot(id,outside):
			return
	var fallback := "indoor_play" if choice=="play" else ("home_task" if choice in ["errand","visit"] else choice)
	var times: Array[int] = [start,1066+_pick(23,id+"optional_retry"),1119+_pick(11,id+"optional_late")]
	for at in times:
		if _try_slot(id,_at_home(fallback,at,at+25+_pick(20,id+"duration"))):
			return

func _route_minutes(from: String, to: String, minor: bool) -> int:
	var key := from+"|"+to
	if not _routes.has(key):
		return -1
	var route: Dictionary = _routes[key]
	if minor and not route["minors_safe"]:
		return -1
	if not route["sheltered"] and _weather=="storm":
		return -1
	var factor := 1.0
	if not route["sheltered"]:
		factor = 1.4 if _weather=="snow" else (1.2 if _weather=="rain" else 1.0)
	return ceili(float(route["minutes"])*factor)

func _allowed_walk(from: String, to: String, start: int, end: int) -> bool:
	if start<0 or end>1440 or start>=end or not _routes.has(from+"|"+to):
		return false
	return _span(start,end,not _routes[from+"|"+to]["sheltered"])

func _span(start: int, end: int, outdoor: bool) -> bool:
	if start<0 or end>1440 or start>=end:
		return false
	if not outdoor:
		return true
	if start<_sunrise or end>_sunset or _weather=="storm":
		return false
	return not (_weather=="heat" and start<960 and end>720)

func _outing(place: String, kind: String, start: int, end: int, minor: bool) -> Dictionary:
	if not _places.has(place) or not _span(start,end,_places[place]["outdoors"]):
		return {}
	if place==_home:
		return _at_home(kind,start,end)
	var out_minutes := _route_minutes(_home,place,minor)
	var in_minutes := _route_minutes(place,_home,minor)
	if out_minutes<1 or in_minutes<1 or not _allowed_walk(_home,place,start-out_minutes,start) \
			or not _allowed_walk(place,_home,end,end+in_minutes):
		return {}
	return {"start":start-out_minutes,"end":end+in_minutes,"parts":[
		{"kind":"travel","from":_home,"place":place,"start":start-out_minutes,"end":start},
		{"kind":kind,"place":place,"start":start,"end":end},
		{"kind":"travel","from":place,"place":_home,"start":end,"end":end+in_minutes}]}

func _at_home(kind: String, start: int, end: int) -> Dictionary:
	return {"start":start,"end":end,"parts":[{"kind":kind,"place":_home,"start":start,"end":end}]}

static func _fits(slots: Array, added: Array) -> bool:
	for i in added.size():
		var activity: Dictionary = added[i]
		if activity.is_empty() or activity["start"]<0 or activity["start"]>=activity["end"] or activity["end"]>1440:
			return false
		for existing: Dictionary in slots:
			if activity["start"]<existing["end"] and existing["start"]<activity["end"]:
				return false
		for j in i:
			if activity["start"]<added[j]["end"] and added[j]["start"]<activity["end"]:
				return false
	return true

func _try_slot(who: String, slot: Dictionary) -> bool:
	if not _fits(_slots[who],[slot]):
		return false
	_slots[who].append(slot)
	return true

func _emit_timeline(id: String) -> Array[Dictionary]:
	var slots: Array = _slots[id]
	slots.sort_custom(func(a: Dictionary,b: Dictionary)->bool:return a["start"]<b["start"])
	var output: Array[Dictionary] = []
	var cursor := 0
	for slot: Dictionary in slots:
		if cursor<slot["start"]:
			output.append({"kind":"home_time","place":_home,"start":cursor,"end":slot["start"]})
		for part: Dictionary in slot["parts"]:
			output.append(part)
		cursor = slot["end"]
	if cursor<1440:
		output.append({"kind":"home_time","place":_home,"start":cursor,"end":1440})
	return output
