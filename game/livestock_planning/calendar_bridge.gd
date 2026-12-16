extends RefCounted
## LR-068: compatibility boundary for one simulated household day.
## Solvers are supplied as Callables; no planner file, scene or persistence
## dependency is loaded here. A successful proposal never executes a duty.
const MAX_GROUPS := 4
const MAX_BOOKINGS := 24
const MAX_STEPS := 144
const ACTIONS := {
	"walk_to_shelter":["home_base","shelter",false],
	"walk_home":["shelter","home_base",false],
	"walk_to_check_yard":["shelter","yard",false],
	"walk_from_check_yard":["yard","shelter",false],
	"walk_from_turnout":["yard","shelter",false],
	"walk_to_collect":["shelter","yard",false],
	"feed_water_check":["shelter","shelter",true],
	"refuge_feed_water_check":["shelter","shelter",true],
	"shade_water_check":["yard","yard",true],
	"escort_out":["shelter","yard",true],
	"escort_in":["yard","shelter",true],
}
var _staged: Dictionary = {}

## Environment supplies independently verified clocks/locations/routes and
## simulated facility capabilities. Caller confirms actual world readiness
## independently. This object issues at most one recoverable simulated offer.
func stage_day(request: Dictionary, inventory: Dictionary, environment: Dictionary,
		make_calendar: Callable, make_husbandry: Callable) -> Dictionary:
	_staged = {}
	if not make_calendar.is_valid() or not make_husbandry.is_valid():
		return _hold("missing_solver")
	var identity := _identity(request,inventory)
	if identity.is_empty():
		return _hold("unlinked_household_or_invalid_caretaker")
	var supplied: Variant = request.get("care",[])
	if not supplied is Array or not supplied.is_empty():
		return _hold("calendar_already_has_care")
	var raw_prior: Variant = environment.get("previous_simulation",{})
	var facility_data: Variant = environment.get("facility_inputs")
	var forecast: Variant = environment.get("forecast")
	var mapping: Variant = environment.get("facility_places")
	if not raw_prior is Dictionary or not facility_data is Dictionary or not forecast is Array \
			or not mapping is Dictionary:
		return _hold("unverified_environment_contract")
	var pre: Variant = make_calendar.call(request.duplicate(true))
	if not _calendar_ok(pre,request,identity):
		return _hold("calendar_blocked")
	var windows := _open_windows(pre,identity)
	if windows.is_empty():
		return _hold("no_explicit_caretaker_home_time")
	var groups := _group_contract(inventory,mapping,request,identity)
	if groups.is_empty():
		return _hold("unverified_facility_mapping")
	var ctx := {"day":request["day_index"],"seed":request["seed"],"season":request["season"],
		"dawn":request["sunrise_min"],"dusk":request["sunset_min"],"caretaker_id":identity["caretaker"],
		"caretaker_windows":windows,"facilities":facility_data.duplicate(true),"weather":forecast.duplicate(true)}
	var upstream: Variant = make_husbandry.call(inventory.duplicate(true),ctx,raw_prior.duplicate(true))
	if not upstream is Dictionary or upstream.get("status")!="planned" or upstream.get("simulation_only")!=true:
		var reason := String(upstream.get("reason","unknown")) if upstream is Dictionary else "invalid_result"
		return _hold("husbandry_blocked",reason)
	var translated := _translate(upstream,request,identity,groups,windows)
	if not translated.get("ok",false):
		return _hold("route_or_husbandry_contract_refused",String(translated.get("reason","unknown")))
	var candidate := request.duplicate(true)
	candidate["care"] = translated["reservations"]
	var placed: Variant = make_calendar.call(candidate)
	if not _calendar_ok(placed,request,identity):
		return _hold("calendar_reservation_invalid")
	var accepted: Variant = placed.get("care")
	if not accepted is Dictionary or accepted.get("executed")!=false or not accepted.get("planned_ids") is Array \
			or not accepted.get("rejected") is Array:
		return _hold("calendar_reservation_invalid")
	# The complete day was submitted as a single bundle. Refuse rather than
	# trying to make a missing turnout/return or unfinished duty look safe.
	var proposed: Array[String] = []
	for r: Dictionary in translated["reservations"]:
		proposed.append(r["id"])
	if not accepted["rejected"].is_empty() or accepted["planned_ids"]!=proposed:
		return _hold("calendar_care_bundle_refused")
	var combined := _overlay(placed,identity,translated["packets"])
	if combined.is_empty():
		return _hold("calendar_reservation_or_travel_mismatch")
	_staged = {"upstream":upstream.duplicate(true),"receipts":translated["observations"].duplicate(true),
		"identity":identity.duplicate(true),"day":request["day_index"]}
	var plans: Dictionary = placed["plans"].duplicate(true)
	plans[identity["caretaker"]] = combined
	return {"status":"simulation_plan_ready","simulation_only":true,"executed":false,
		"household_id":identity["household"],"caretaker_id":identity["caretaker"],
		"site_id":identity["site"],"day":request["day_index"],"seed":request["seed"],
		"free_before_care":windows,"reservation_ids":proposed,"plans":plans,
		"animal_intents":upstream["groups"].duplicate(true),"required_receipts":upstream["required_receipts"].duplicate()}

## A scheduler's accepted reservations cannot mint acknowledgements.
## Receive exact, separately observed simulation steps (not save or live claims).
## One success consumes the offered day; an incomplete attempt may be retried.
func confirm_simulated_day(observed: Array, acknowledge_upstream: Callable) -> Dictionary:
	if _staged.is_empty() or not acknowledge_upstream.is_valid():
		return _hold("no_pending_simulated_day")
	var expected: Dictionary = _staged["receipts"]
	if observed.size()!=expected.size():
		return _hold("observed_receipts_incomplete")
	var seen: Dictionary = {}
	var receipts: Array[String] = []
	for event: Variant in observed:
		if not event is Dictionary or event.get("kind")!="observed_simulated_care" \
				or event.get("simulation_only")!=true or not event.get("receipt") is String:
			return _hold("invalid_observed_receipt")
		var key: String = event["receipt"]
		if seen.has(key) or not expected.has(key):
			return _hold("unissued_or_duplicate_receipt")
		for field in expected[key]:
			if event.get(field)!=expected[key][field]:
				return _hold("observed_receipt_mismatch")
		seen[key] = true
		receipts.append(key)
	var upstream: Dictionary = _staged["upstream"]
	var result: Variant = acknowledge_upstream.call(upstream.duplicate(true),receipts)
	if not result is Dictionary or result.get("status")!="simulated_day_acknowledged" \
			or not result.get("state") is Dictionary or result["state"]!=upstream.get("state_if_completed"):
		return _hold("upstream_did_not_acknowledge_same_day")
	_staged = {}
	return {"status":"simulated_day_acknowledged","simulation_only":true,
		"state_candidate":result["state"].duplicate(true),"persisted":false}

static func _hold(reason: String, upstream_reason: String = "") -> Dictionary:
	return {"status":"blocked","simulation_only":true,"executed":false,"reason":reason,
		"upstream_reason":upstream_reason,"plans":{},"required_receipts":[]}

static func _identity(request: Dictionary, inventory: Dictionary) -> Dictionary:
	var home: Variant = request.get("household")
	if not home is Dictionary or not home.get("members") is Array or home["members"].size()>6 \
			or not home.get("home_binding") is Dictionary or not inventory.get("home_binding") is Dictionary:
		return {}
	var wanted: Variant = inventory.get("caretaker_id")
	var local: Dictionary = home["home_binding"]
	# A later registry may resolve an initially unplaced design row (p023).
	# Require explicit matching only when the pinned inventory already had
	# a real link; never use an old binding as a substitute live home.
	var original: Dictionary = inventory["home_binding"]
	if not _id(home.get("id")) or not _id(home.get("site_id")) or not _id(wanted) \
			or local.get("state")!="existing_home" or not _id(local.get("home_id")) \
			or home.get("id")!=inventory.get("household_id") or home.get("site_id")!=inventory.get("site_id") \
			or original.get("state") not in ["existing_home","awaiting_placement"] \
			or (original.get("state")=="existing_home" and original.get("home_id")!=local.get("home_id")) \
			or (original.get("state")=="awaiting_placement" and original.get("home_id")!=null):
		return {}
	var matches := 0
	for member: Variant in home["members"]:
		if member is Dictionary and member.get("id")==wanted:
			if not _whole(member.get("age_years"),18,110) or member.get("life_stage") not in ["adult","elder"]:
				return {}
			matches += 1
	if matches!=1:
		return {}
	return {"household":home["id"],"caretaker":wanted,"site":home["site_id"],"home":local["home_id"]}

static func _calendar_ok(value: Variant, request: Dictionary, identity: Dictionary) -> bool:
	return value is Dictionary and value.get("ok")==true and value.get("schema")==1 \
		and value.get("household_id")==identity["household"] and value.get("home_id")==identity["home"] \
		and value.get("site_id")==identity["site"] and value.get("day_index")==request.get("day_index") \
		and value.get("seed")==request.get("seed") and value.get("season")==request.get("season") \
		and value.get("weather")==request.get("weather") and value.get("sunrise_min")==request.get("sunrise_min") \
		and value.get("sunset_min")==request.get("sunset_min") and value.get("plans") is Dictionary \
		and value["plans"].get(identity["caretaker"]) is Array

static func _open_windows(calendar: Dictionary, identity: Dictionary) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	var status: Variant = calendar.get("care")
	var events: Array = calendar["plans"][identity["caretaker"]]
	if not status is Dictionary or status.get("planned_ids")!=[] or status.get("rejected")!=[] \
			or status.get("executed")!=false or events.size()>144:
		return []
	var tail := 0
	for item: Variant in events:
		if not item is Dictionary or item.has("care_id") or not _whole(item.get("end"),tail+1,1440) \
				or item.get("start")!=tail:
			return []
		tail = int(item["end"])
		if item.get("kind")=="home_time":
			if item.get("place")!=identity["home"]:
				return []
			output.append({"start":int(item["start"]),"end":tail})
	if tail!=1440 or output.size()>18:
		return []
	return output

static func _group_contract(inventory: Dictionary, mapping: Dictionary,
		request: Dictionary, identity: Dictionary) -> Dictionary:
	var raw: Variant = inventory.get("groups")
	var places: Variant = request.get("locations")
	if not raw is Array or raw.is_empty() or raw.size()>MAX_GROUPS or mapping.size()!=raw.size() \
			or not places is Array or places.size()>24:
		return {}
	var index: Dictionary = {}
	for place: Variant in places:
		if not place is Dictionary or not _id(place.get("id")) or index.has(place["id"]):
			return {}
		index[place["id"]] = place
	var groups: Dictionary = {}
	var unique_sites: Dictionary = {}
	var animals_seen: Dictionary = {}
	for row: Variant in raw:
		if not row is Dictionary or not _id(row.get("id")) or not _id(row.get("species_id")) \
				or not row.get("shelter") is Dictionary or not _id(row["shelter"].get("id")) \
				or not row.get("animals") is Array or row["animals"].is_empty() or row["animals"].size()>20:
			return {}
		var group: String = row["id"]
		var link: Variant = mapping.get(group)
		if groups.has(group) or not link is Dictionary or not _id(link.get("shelter_location")) \
				or link.get("inventory_shelter_id")!=row["shelter"]["id"]:
			return {}
		var shelter: String = link["shelter_location"]
		var yard: Variant = link.get("yard_location","")
		if not _care_site(index,shelter,identity,false) or unique_sites.has(shelter) \
				or (yard!="" and (not _id(yard) or yard==shelter or unique_sites.has(yard)
				or not _care_site(index,yard,identity,true))):
			return {}
		unique_sites[shelter] = true
		if yard!="":
			unique_sites[yard] = true
		var members: Array[String] = []
		for animal: Variant in row["animals"]:
			if not animal is Dictionary or not _id(animal.get("id")) or animals_seen.has(animal["id"]):
				return {}
			animals_seen[animal["id"]] = true
			members.append(animal["id"])
		members.sort()
		groups[group] = {"shelter":shelter,"yard":yard,"home_base":identity["home"],
			"animals":members,"species":row["species_id"]}
	return groups

static func _care_site(index: Dictionary, id: String, identity: Dictionary, outdoor: bool) -> bool:
	var node: Variant = index.get(id)
	return node is Dictionary and node.get("kind")=="care" and node.get("outdoors")==outdoor \
		and node.get("site_id")==identity["site"] and node.get("household_id")==identity["household"]

static func _translate(plan: Dictionary, request: Dictionary, who: Dictionary, groups: Dictionary,
		windows: Array[Dictionary]) -> Dictionary:
	var appointments: Variant = plan.get("appointments")
	var receipts: Variant = plan.get("required_receipts")
	var actors: Variant = plan.get("groups")
	var state: Variant = plan.get("state_if_completed")
	if plan.get("household_id")!=who["household"] or plan.get("caretaker_id")!=who["caretaker"] \
			or plan.get("day")!=request.get("day_index") or not actors is Array or actors.size()!=groups.size() \
			or not appointments is Array or appointments.is_empty() or appointments.size()>MAX_STEPS \
			or not receipts is Array or receipts.is_empty() or receipts.size()>MAX_BOOKINGS \
			or not state is Dictionary or state.get("household_id")!=who["household"] \
			or state.get("day")!=plan.get("day") or state.get("seed")!=request.get("seed") or state.get("version")!=1:
		return _bad("planning_envelope_identity")
	var actor_ids: Dictionary = {}
	for actor: Variant in actors:
		if not actor is Dictionary or not _id(actor.get("group_id")) or not groups.has(actor["group_id"]) \
				or actor_ids.has(actor["group_id"]) or not actor.get("animal_ids") is Array:
			return _bad("unknown_or_duplicate_group")
		var linked: Dictionary = groups[actor["group_id"]]
		var copy: Array = actor["animal_ids"].duplicate()
		for animal: Variant in copy:
			if not _id(animal):
				return _bad("unknown_animal_identity")
		copy.sort()
		if actor.get("species")!=linked["species"] or copy!=linked["animals"]:
			return _bad("changed_inventory_identity")
		actor_ids[actor["group_id"]] = true
	var route_index: Dictionary = {}
	for route: Dictionary in request.get("routes",[]):
		route_index[route["from"]+"|"+route["to"]] = route
	var tail := 0
	var index := 0
	var previous := ""
	var active_group := ""
	var packet: Array[Dictionary] = []
	var packets: Dictionary = {}
	var reservations: Array[Dictionary] = []
	var observations: Dictionary = {}
	var current_receipt_count := 0
	for step: Variant in appointments:
		if not step is Dictionary or not _id(step.get("group_id")) or not groups.has(step["group_id"]) \
				or step.get("caretaker_id")!=who["caretaker"] or not _whole(step.get("start"),tail,1439) \
				or not _whole(step.get("end"),int(step["start"])+1,1440) or not step.get("receipt") is String \
				or not ACTIONS.has(step.get("action")):
			return _bad("invalid_or_overlapping_appointment")
		var logic: Array = ACTIONS[step["action"]]
		var receipt: String = step["receipt"]
		var linked: Dictionary = groups[step["group_id"]]
		if step.get("from")!=logic[0] or step.get("to")!=logic[1] or logic[2]!=(not receipt.is_empty()):
			return _bad("invalid_appointment_path_or_receipt")
		if packet.is_empty():
			if logic[0]!="home_base":
				return _bad("packet_not_from_home")
			active_group = step["group_id"]
			previous = "home_base"
		elif step["start"]!=tail or active_group!=step["group_id"]:
			return _bad("packet_boundary_or_group_jump")
		if logic[0]!=previous:
			return _bad("disconnected_appointment")
		var from: String = linked[logic[0]]
		var to: String = linked[logic[1]]
		var start := int(step["start"])
		var end := int(step["end"])
		if from.is_empty() or to.is_empty() or (from!=to and not _walk(request,route_index,from,to,start,end)) \
				or (from==to and logic[0]=="yard" and not _outdoor(request,start,end)):
			return _bad("unverified_exact_route_time_or_daylight")
		var part := {"kind":"care_action" if from==to else "care_travel","from":from,"place":to,
			"start":start,"end":end,"phase":step["action"],"group_id":active_group,"receipt":receipt}
		packet.append(part)
		if not receipt.is_empty():
			if not _valid_receipt(receipt,plan["day"],active_group,step["action"]) or observations.has(receipt):
				return _bad("invalid_or_duplicate_receipt_id")
			observations[receipt] = {"receipt":receipt,"household_id":who["household"],
				"caretaker_id":who["caretaker"],"day":plan["day"],"group_id":active_group,
				"phase":step["action"],"from":from,"place":to,"start":start,"end":end}
			current_receipt_count += 1
		previous = logic[1]
		tail = end
		if previous=="home_base":
			if packet.size()<3 or index>=MAX_BOOKINGS or current_receipt_count!=1 \
					or not _inside_one_window(windows,packet[0]["start"],tail):
				return _bad("incomplete_or_unavailable_round_trip")
			var rid := "care_%07d_%02d"%[plan["day"],index]
			reservations.append({"id":rid,"member_id":who["caretaker"],"place":linked["shelter"],
				"start":packet[0]["end"],"end":packet[-1]["start"],"bundle":"husbandry_day"})
			packets[rid] = packet
			packet = []
			index += 1
			current_receipt_count = 0
	if not packet.is_empty() or observations.size()!=receipts.size():
		return _bad("incomplete_appointment_or_receipt_catalog")
	var collected := {}
	for receipt: Variant in receipts:
		if not receipt is String or collected.has(receipt) or not observations.has(receipt):
			return _bad("unissued_or_duplicate_receipt_catalog")
		collected[receipt] = true
	return {"ok":true,"reservations":reservations,"packets":packets,"observations":observations}

static func _valid_receipt(raw: String, day: int, group: String, phase: String) -> bool:
	var suffix := ""
	match phase:
		"feed_water_check":
			suffix = "morning" if raw.ends_with(":morning") else "evening"
		"refuge_feed_water_check","shade_water_check":
			suffix = "midday"
		"escort_out","escort_in":
			suffix = phase
	return not suffix.is_empty() and raw=="%d:%s:%s"%[day,group,suffix]

static func _inside_one_window(windows: Array[Dictionary], start: int, end: int) -> bool:
	for window in windows:
		if start>=window["start"] and end<=window["end"]:
			return true
	return false

static func _walk(request: Dictionary, index: Dictionary, from: String, to: String, start: int, end: int) -> bool:
	var route: Variant = index.get(from+"|"+to)
	if not route is Dictionary:
		return false
	var speed_factor := 1.0
	if not route["sheltered"]:
		if not _outdoor(request,start,end):
			return false
		if request["weather"]=="rain":
			speed_factor = 1.2
		elif request["weather"]=="snow":
			speed_factor = 1.4
	return end-start==ceili(float(route["minutes"])*speed_factor)

static func _outdoor(request: Dictionary, start: int, end: int) -> bool:
	return start>=request["sunrise_min"] and end<=request["sunset_min"] and request["weather"]!="storm" \
		and not (request["weather"]=="heat" and start<960 and end>720)

static func _overlay(calendar: Dictionary, who: Dictionary, packets: Dictionary) -> Array[Dictionary]:
	var calendar_parts: Array = calendar["plans"][who["caretaker"]]
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	var cursor := 0
	var i := 0
	while i<calendar_parts.size():
		var part: Variant = calendar_parts[i]
		if not part is Dictionary or part.get("start")!=cursor or not _whole(part.get("end"),cursor+1,1440):
			return []
		if not part.has("care_id"):
			result.append(part.duplicate(true))
			cursor = int(part["end"])
			i += 1
			continue
		var rid: Variant = part.get("care_id")
		if not rid is String or seen.has(rid) or not packets.has(rid) or i+2>=calendar_parts.size():
			return []
		var activity: Variant = calendar_parts[i+1]
		var returned: Variant = calendar_parts[i+2]
		var exact: Array = packets[rid]
		var first: Dictionary = exact[0]
		var last: Dictionary = exact[-1]
		if not activity is Dictionary or not returned is Dictionary or activity.get("care_id")!=rid \
				or returned.get("care_id")!=rid or part.get("kind")!="travel" \
				or activity.get("kind")!="care" or returned.get("kind")!="travel" \
				or not _same_leg(part,first) or not _same_leg(returned,last) \
				or activity.get("place")!=first["place"] or activity.get("start")!=first["end"] \
				or activity.get("end")!=last["start"]:
			return []
		for adapted: Dictionary in exact:
			var entry := adapted.duplicate(true)
			entry["reservation_id"] = rid
			result.append(entry)
		cursor = int(last["end"])
		i += 3
		seen[rid] = true
	if cursor!=1440 or seen.size()!=packets.size():
		return []
	return result

static func _same_leg(accepted: Dictionary, translated: Dictionary) -> bool:
	return accepted.get("from")==translated.get("from") and accepted.get("place")==translated.get("place") \
		and accepted.get("start")==translated.get("start") and accepted.get("end")==translated.get("end")

static func _bad(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}

static func _whole(value: Variant, lo: int, hi: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value>=lo and value<=hi and floorf(float(value))==float(value)

static func _id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length()>56:
		return false
	for i in value.length():
		var c: int = value.unicode_at(i)
		if (c<97 or c>122) and (c<48 or c>57) and c!=95 and c!=45:
			return false
	return true
