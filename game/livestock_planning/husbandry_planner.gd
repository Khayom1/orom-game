extends RefCounted
## LR-068 deterministic, non-authoritative household husbandry planning.
## All times are minutes of one game day and all intervals are half-open.
const DAY_MINUTES := 1440
const WEATHER := ["clear", "light_rain", "heavy_rain", "snow", "high_wind", "heat", "wet_ground", "unknown"]
const SEASONS := ["spring", "summer", "autumn", "winter"]
const YOUNG := {"cattle": "calf", "sheep": "lamb", "goat": "kid", "chicken": "chick",
	"domestic_duck": "", "dog": "", "cat": ""}
const COMPANIONS := ["dog", "cat"]
const RUMINANTS := ["cattle", "sheep", "goat"]
const CARE := ["morning", "midday", "evening"]
const VERSION := 1

static func plan_day(household: Dictionary, input: Dictionary, previous: Dictionary = {}) -> Dictionary:
	var household_id: Variant = household.get("household_id")
	var caretaker: Variant = household.get("caretaker_id")
	var raw: Variant = household.get("groups")
	if not _id(household_id) or not _id(caretaker) or not raw is Array or raw.is_empty() or raw.size()>4:
		return _hold("inventory_invalid")
	if input.get("caretaker_id") != caretaker:
		return _hold("caretaker_mismatch")
	if not _whole(input.get("day"), 0, 999999) or not _whole(input.get("seed"), 0, 2147483647):
		return _hold("calendar_invalid")
	if not _whole(input.get("dawn"), 180, 720) or not _whole(input.get("dusk"), 785, 1380) or input.get("season") not in SEASONS:
		return _hold("daylight_invalid")
	var day: int = int(input.day)
	var dawn: int = int(input.dawn)
	var dusk: int = int(input.dusk)
	var seed: int = int(input.seed)
	if dusk-dawn < 285:
		return _hold("daylight_invalid")
	var weather := _times(input.get("weather"), true)
	var duty := _times(input.get("caretaker_windows"), false)
	if not weather.ok or not duty.ok:
		return _hold("forecast_or_caretaker_windows_invalid")
	var facilities: Variant = input.get("facilities")
	if not facilities is Dictionary or facilities.size() != raw.size():
		return _hold("facility_contract_invalid")
	var groups: Array[Dictionary] = []
	var keys := {}
	var animal_ids := {}
	var shelter_ids := {}
	for entry: Variant in raw:
		var parsed := _group(entry, animal_ids)
		if not parsed.get("ok", false) or keys.has(parsed.get("id")) or shelter_ids.has(parsed.get("shelter_id")):
			return _hold("inventory_group_invalid")
		keys[parsed.id] = true
		shelter_ids[parsed.shelter_id] = true
		var site: Variant = facilities.get(parsed.id)
		if not site is Dictionary:
			return _hold("facility_contract_invalid", parsed.id)
		# A water check event cannot compensate for no continuous clean supply.
		if not _yes(site.get("shelter_water_continuous")):
			return _hold("shelter_water_unverified", parsed.id)
		if not _yes(site.get("dry_shelter")) or not _yes(site.get("shelter_feed_ready")) or not _yes(site.get("weather_safe_refuge")):
			return _hold("shelter_or_feed_unverified", parsed.id)
		if not _whole(site.get("shelter_capacity"), parsed.count, 48) or not _whole(site.get("home_access_min"), 1, 18):
			return _hold("capacity_or_shelter_travel_invalid", parsed.id)
		if parsed.has_dependents and not _yes(site.get("age_separated_feed")):
			return _hold("dependent_care_unverified", parsed.id)
		parsed.site = site
		parsed.access = int(site.home_access_min)
		groups.append(parsed)
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.id) < String(b.id))
	if not _prior_ok(previous, household_id, seed, day, keys):
		return _hold("history_invalid")

	var bookings: Array[Dictionary] = []
	var by_group := {}
	# Fit indispensable chores first. Optional travel can never displace these.
	# Every caretaker block starts/ends at the same fictional home reference.
	var daylight := dusk-dawn
	var noon := dawn + int(daylight/2.0)
	var split_early := dawn + int((noon-dawn)/2.0)
	var split_late := noon + int((dusk-noon)/2.0)
	var bounds: Array[Vector2i] = [
		Vector2i(maxi(0,dawn-55), mini(dawn+135,split_early)),
		Vector2i(maxi(noon-66,split_early), mini(noon+72,split_late)),
		Vector2i(maxi(dusk-95,split_late), mini(DAY_MINUTES,dusk+55))]
	for period in range(3):
		for actor: Dictionary in groups:
			if period==1 and actor.species in COMPANIONS:
				continue
			var work := _care_length(actor.species, actor.count, period)
			var pad: int = actor.access
			var limit: Vector2i = bounds[period]
			var jitter := _variety(seed, day, household_id, actor.id, period, previous)
			var prefer := limit.x + int((limit.y-limit.x)*.24) + jitter
			var slot := _take(duty.items, bookings, limit.x, limit.y, work+pad*2, prefer)
			if slot < 0:
				# All or nothing: no half schedule masquerades as an acceptable day.
				return _hold("essential_round_does_not_fit", actor.id)
			var row := {"kind": "care", "period": period, "group_id": actor.id, "start": slot,
				"end": slot+work+pad*2, "access": pad, "work_start": slot+pad, "work_end": slot+pad+work,
				"place": "shelter", "site_out": 0, "site_back": 0}
			bookings.append(row)
			if not by_group.has(actor.id):
				by_group[actor.id] = []
			by_group[actor.id].append(row)

	var timelines := []
	var state_rows := {}
	for actor: Dictionary in groups:
		var rounds: Array = by_group[actor.id]
		var choice := _turnout(actor, rounds, input.season, weather.items, duty.items, bookings, dawn, dusk)
		var spans: Array[Dictionary] = []
		var disposition := "shelter_feed"
		var old: Dictionary = previous.get("groups", {}).get(actor.id, {})
		var history := {"shelter_streak": mini(1000000,int(old.get("shelter_streak",0))+1),
			"last_turnout_day": int(old.get("last_turnout_day",-1))}
		if choice.get("accepted", false):
			disposition = "graze" if actor.species in RUMINANTS else "supervised_yard"
			var mid: Dictionary = rounds[1]
			if choice.mid_on_yard:
				mid.start -= choice.out_min
				mid.end += choice.back_min
				mid.place = "yard"
				mid.site_out = choice.out_min
				mid.site_back = choice.back_min
			bookings.append(choice.dispatch)
			bookings.append(choice.collect)
			spans.append(_area(0, choice.leave, "shelter", "safe_rest"))
			spans.append(_area(choice.leave, choice.arrive, "route", "escort_out"))
			spans.append(_area(choice.arrive, choice.depart, "yard", disposition))
			spans.append(_area(choice.depart, choice.home_by, "route", "escort_in"))
			spans.append(_area(choice.home_by, DAY_MINUTES, "shelter", "safe_rest"))
			history = {"shelter_streak": 0, "last_turnout_day": day}
		else:
			spans.append(_area(0, DAY_MINUTES, "shelter", "shelter_feed_and_refuge"))
		timelines.append({"group_id": actor.id, "species": actor.species, "animal_ids": actor.ids,
			"companions": actor.companions, "feed": actor.feed, "day_disposition": disposition,
			"turnout_reason": choice.reason, "occupancy": spans})
		state_rows[actor.id] = history

	bookings.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return int(a.start) < int(b.start))
	var appointments: Array[Dictionary] = []
	var receipts: Array[String] = []
	for booking: Dictionary in bookings:
		_expand(booking, day, caretaker, appointments, receipts)
	return {"status": "planned", "simulation_only": true, "household_id": household_id, "day": day,
		"caretaker_id": caretaker, "groups": timelines, "appointments": appointments,
		"required_receipts": receipts, "state_if_completed": {"version": VERSION, "household_id": household_id,
			"day": day, "seed": seed, "groups": state_rows}}

static func confirm_simulated_day(plan: Dictionary, receipt_ids: Array) -> Dictionary:
	# Caller supplies receipts from successful, independently observed actions.
	# This is a pure acknowledgement; it neither writes a save nor asserts care.
	if plan.get("status")!="planned" or not _yes(plan.get("simulation_only")):
		return _hold("no_complete_plan")
	var required: Variant = plan.get("required_receipts")
	var state: Variant = plan.get("state_if_completed")
	if not required is Array or required.is_empty() or required.size()>24 or not state is Dictionary:
		return _hold("receipt_contract_invalid")
	if receipt_ids.size()!=required.size():
		return _hold("receipt_set_incomplete")
	var seen := {}
	for item: Variant in receipt_ids:
		if not item is String or seen.has(item) or not required.has(item):
			return _hold("receipt_set_invalid")
		seen[item] = true
	return {"status": "simulated_day_acknowledged", "state": state.duplicate(true)}

static func _hold(reason: String, group_id: String = "") -> Dictionary:
	return {"status": "blocked", "simulation_only": true, "reason": reason, "group_id": group_id,
		"groups": [], "appointments": [], "required_receipts": []}

static func _whole(value: Variant, lo: int, hi: int) -> bool:
	if value is int:
		return value >= lo and value <= hi
	return value is float and is_finite(value) and floorf(value)==value and value >= lo and value <= hi

static func _id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length()>96:
		return false
	for i in value.length():
		var c: int = value.unicode_at(i)
		if not (c==95 or (c>=97 and c<=122) or (c>=48 and c<=57)):
			return false
	return true

static func _yes(value: Variant) -> bool:
	return value is bool and value

static func _times(value: Variant, full_forecast: bool) -> Dictionary:
	if not value is Array or value.is_empty() or value.size()>(48 if full_forecast else 18):
		return {"ok": false}
	var out: Array[Dictionary] = []
	var tail := 0
	for item: Variant in value:
		if not item is Dictionary:
			return {"ok": false}
		var first: Variant = item.get("start")
		var last: Variant = item.get("end")
		if not _whole(first, tail, DAY_MINUTES-1) or not _whole(last, int(first)+1, DAY_MINUTES):
			return {"ok": false}
		var row := {"start": int(first), "end": int(last)}
		if full_forecast:
			if first!=tail or item.get("code") not in WEATHER:
				return {"ok": false}
			row.code = item.code
		tail = int(last)
		out.append(row)
	return {"ok": not full_forecast or tail==DAY_MINUTES, "items": out}

static func _group(entry: Variant, used: Dictionary) -> Dictionary:
	if not entry is Dictionary:
		return {"ok":false}
	var gid: Variant = entry.get("id")
	var species: Variant = entry.get("species_id")
	var animals: Variant = entry.get("animals")
	var care: Variant = entry.get("care")
	var range_data: Variant = entry.get("range")
	var shelter: Variant = entry.get("shelter")
	if not _id(gid) or species not in YOUNG or not animals is Array or animals.is_empty() or animals.size()>12:
		return {"ok":false}
	if not care is Dictionary or not _id(care.get("feed")) or not range_data is Dictionary or not shelter is Dictionary:
		return {"ok":false}
	if not _id(shelter.get("id")) or not _whole(shelter.get("capacity"),animals.size(),48):
		return {"ok":false}
	if not _yes(shelter.get("separate_from_other_species")) or not _yes(shelter.get("dry_resting_area")):
		return {"ok":false}
	var water: Variant = care.get("water")
	if not water is Dictionary or water.get("clean_drinking_access")!="continuous":
		return {"ok":false}
	var locations: Variant = water.get("locations")
	if not locations is Array or not locations.has("shelter"):
		return {"ok":false}
	var by_id := {}
	var ids: Array[String] = []
	var links := {}
	for animal: Variant in animals:
		if not animal is Dictionary or not _id(animal.get("id")) or used.has(animal.id):
			return {"ok": false}
		if animal.get("life_stage")!="adult" and (YOUNG[species]=="" or animal.get("life_stage")!=YOUNG[species]):
			return {"ok": false}
		by_id[animal.id] = animal
		used[animal.id] = true
		ids.append(animal.id)
	for animal: Variant in animals:
		if animal.life_stage=="adult":
			continue
		var dam: Variant = animal.get("guardian_id")
		if not _id(dam) or not by_id.has(dam):
			return {"ok": false}
		var guardian: Dictionary = by_id[dam]
		if guardian.get("life_stage")!="adult" or guardian.get("sex")!="female":
			return {"ok": false}
		links[animal.id] = dam
	return {"ok":true, "id":gid, "species":species, "count":animals.size(), "ids":ids, "companions": links, "shelter_id": shelter.id,
		"has_dependents": not links.is_empty(), "feed":care.feed,
		"bounded_yard": range_data.get("mode")=="fenced_day_yard" and _yes(range_data.get("no_road_or_river_crossing"))
			and range_data.get("weather_fallback")=="stay_at_shelter" and locations.has("day_yard")}

static func _prior_ok(state: Dictionary, home: String, seed: int, day: int, keys: Dictionary) -> bool:
	if state.is_empty():
		return true
	if day==0 or state.get("version")!=VERSION or state.get("household_id")!=home or state.get("seed")!=seed or state.get("day")!=day-1:
		return false
	var old: Variant = state.get("groups")
	if not old is Dictionary or old.size()!=keys.size():
		return false
	for id: String in keys:
		var item: Variant = old.get(id)
		if not item is Dictionary or not _whole(item.get("last_turnout_day"),-1,day-1) or not _whole(item.get("shelter_streak"),0,1000000):
			return false
		if (item.last_turnout_day==day-1) != (item.shelter_streak==0) or item.shelter_streak>day:
			return false
		if item.last_turnout_day>=0 and item.shelter_streak!=day-1-item.last_turnout_day:
			return false
	return true

static func _variety(seed: int, day: int, home: String, group: String, period: int, previous: Dictionary) -> int:
	var old: Dictionary = previous.get("groups",{}).get(group,{})
	var stamp := "%d/%d/%s/%s/%d/%d" % [seed,day,home,group,period,int(old.get("shelter_streak",0))]
	return int(stamp.sha256_text().substr(0,8).hex_to_int() % 33)-16

static func _care_length(species: String, count: int, period: int) -> int:
	if species in COMPANIONS:
		return 8+count
	if species in RUMINANTS:
		return (8 if period==1 else 12)+count
	return (7 if period==1 else 10)+count

static func _gaps(windows: Array, bookings: Array) -> Array[Vector2i]:
	var sorted := bookings.duplicate()
	sorted.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return int(a.start)<int(b.start))
	var result: Array[Vector2i] = []
	for window: Dictionary in windows:
		var start: int = window.start
		var end: int = window.end
		for b: Dictionary in sorted:
			if b.end<=start:
				continue
			if b.start>=end:
				break
			if b.start>start:
				result.append(Vector2i(start, int(b.start)))
			start = maxi(start,int(b.end))
			if start>=end:
				break
		if start<end:
			result.append(Vector2i(start,end))
	return result

static func _take(windows: Array, bookings: Array, earliest: int, latest: int, length: int, preferred: int) -> int:
	var gaps := _gaps(windows, bookings)
	for floor_at: int in [maxi(earliest,preferred), earliest]:
		for gap: Vector2i in gaps:
			var start := maxi(floor_at,gap.x)
			if start+length<=mini(latest,gap.y):
				return start
	return -1

static func _safe_periods(forecast: Array, adult_ruminants_only: bool) -> Array[Vector2i]:
	var valid: Array[Vector2i] = []
	for weather: Dictionary in forecast:
		# Unknown, rain with unsafe footing, snow, wind and heat are unsuitable.
		# Only with separate footing verification can an adult ruminant group
		# use a light-rain interval. Mature status never waives water or shade.
		if weather.code!="clear" and not (weather.code=="light_rain" and adult_ruminants_only):
			continue
		if not valid.is_empty() and valid[-1].y==weather.start:
			valid[-1] = Vector2i(valid[-1].x, int(weather.end))
		else:
			valid.append(Vector2i(int(weather.start), int(weather.end)))
	return valid

static func _fits(windows: Array, bookings: Array, lo: int, hi: int) -> bool:
	for gap: Vector2i in _gaps(windows,bookings):
		if gap.x<=lo and gap.y>=hi:
			return true
	return false

static func _turnout(actor: Dictionary, rounds: Array, season: String, weather: Array, duty: Array,
		bookings: Array, dawn: int, dusk: int) -> Dictionary:
	var site: Dictionary = actor.site
	if actor.species in COMPANIONS:
		return {"reason":"companion_refuge"}
	if season=="winter" or not actor.bounded_yard:
		return {"reason":"season_or_inventory_shelter"}
	if not _yes(site.get("yard_available")) or not _yes(site.get("safe_bounded_route")) or not _yes(site.get("yard_shade_and_refuge")):
		return {"reason":"yard_or_route_unverified"}
	if not _yes(site.get("yard_water_continuous")) or not _yes(site.get("route_water_continuous")):
		return {"reason":"turnout_water_unverified"}
	if actor.has_dependents and not _yes(site.get("dependent_safe_yard")):
		return {"reason":"dependent_yard_unverified"}
	if not _whole(site.get("to_yard_min"),1,35) or not _whole(site.get("from_yard_min"),1,35):
		return {"reason":"route_duration_unverified"}
	var outward := int(site.to_yard_min)
	var inward := int(site.from_yard_min)
	var access: int = actor.access
	var length := access*2+outward+inward
	var min_yard := 70 if actor.species in RUMINANTS else 38
	var morning: Dictionary = rounds[0]
	var mid: Dictionary = rounds[1]
	var evening: Dictionary = rounds[2]
	var buffered_day_begin := maxi(dawn+18,int(morning.end))
	var buffered_day_end := mini(dusk-22,int(evening.start))
	var gaps := _gaps(duty, bookings)
	var mild: bool = actor.species in RUMINANTS and not actor.has_dependents and _yes(site.get("rain_safe_footing"))
	for safe: Vector2i in _safe_periods(weather, mild):
		var lo := maxi(safe.x, buffered_day_begin)
		var hi := mini(safe.y, buffered_day_end)
		if hi-lo < length+min_yard:
			continue
		for first_gap: Vector2i in gaps:
			var send := maxi(lo,first_gap.x)
			if send+length>mini(first_gap.y,hi):
				continue
			var arrive := send+access+outward
			for index in range(gaps.size()-1,-1,-1):
				var last_gap: Vector2i = gaps[index]
				var collect := mini(last_gap.y,hi)-length
				if collect<maxi(last_gap.x,send+length):
					continue
				var depart := collect+access+outward
				if depart-arrive<min_yard:
					continue
				var at_yard: bool = mid.work_start>=arrive and mid.work_end<=depart
				# A midday job is entirely at one location. No invisible jump
				# from home to pasture: its extra travel must also fit.
				if not at_yard and not (mid.work_end<=send+access or mid.work_start>=depart+inward):
					continue
				var depart_task := {"kind": "escort_out", "group_id": actor.id, "start": send, "end": send+length,
					"access": access, "site_out": outward, "site_back": inward}
				var return_task := {"kind": "escort_in", "group_id": actor.id, "start": collect, "end": collect+length,
					"access": access, "site_out": outward, "site_back": inward}
				if at_yard:
					var other := bookings.duplicate()
					other.erase(mid)
					other.append(depart_task)
					other.append(return_task)
					if not _fits(duty,other,int(mid.start)-outward,int(mid.end)+inward):
						continue
				return {"accepted":true,"reason":"safe_interval","dispatch":depart_task,"collect":return_task,
					"leave":send+access,"arrive":arrive,"depart":depart,"home_by":depart+inward,
					"mid_on_yard":at_yard,"out_min":outward,"back_min":inward}
	return {"reason":"weather_daylight_or_caretaker_conflict"}

static func _area(start: int,end: int,area: String,activity: String) -> Dictionary:
	return {"start":start,"end":end,"area":area,"activity":activity,"water":"continuous"}

static func _expand(b: Dictionary, day: int, caretaker: String, out: Array[Dictionary], required: Array[String]) -> void:
	var cursor: int = b.start
	var token := "%d:%s:" % [day,b.group_id]
	cursor = _move(out,cursor,int(b.access), b.group_id,caretaker,"home_base","shelter","walk_to_shelter")
	if b.kind=="care":
		if b.place=="yard":
			cursor = _move(out,cursor,int(b.site_out), b.group_id,caretaker,"shelter","yard","walk_to_check_yard")
		var id: String = token+String(CARE[b.period])
		var action := "feed_water_check" if b.period!=1 else ("shade_water_check" if b.place=="yard" else "refuge_feed_water_check")
		var work := int(b.work_end)-int(b.work_start)
		cursor = _move(out,cursor,work,b.group_id,caretaker,b.place,b.place,action,id)
		required.append(id)
		if b.place=="yard":
			cursor = _move(out,cursor,int(b.site_back),b.group_id,caretaker,"yard","shelter","walk_from_check_yard")
	else:
		var with_animals: bool = b.kind=="escort_out"
		var id := token+String(b.kind)
		cursor = _move(out,cursor,int(b.site_out),b.group_id,caretaker,"shelter","yard",
			"escort_out" if with_animals else "walk_to_collect",id if with_animals else "")
		cursor = _move(out,cursor,int(b.site_back),b.group_id,caretaker,"yard","shelter",
			"walk_from_turnout" if with_animals else "escort_in","" if with_animals else id)
		required.append(id)
	_move(out,cursor,int(b.access),b.group_id,caretaker,"shelter","home_base","walk_home")

static func _move(result: Array[Dictionary], start: int, length: int, group: String, caretaker: String,
		from_area: String, to_area: String, action: String, receipt: String = "") -> int:
	var finish := start+length
	result.append({"start":start,"end":finish,"group_id":group,"caretaker_id":caretaker,
		"from":from_area,"to":to_area,"action":action,"receipt":receipt})
	return finish
