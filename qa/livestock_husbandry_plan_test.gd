extends SceneTree

const Planner = preload("res://game/livestock_planning/husbandry_planner.gd")
const INVENTORY := "res://assets/livestock/lr060_inventory.v1.json"
var checks := 0
var failures := 0
var proof := {"rows": 0, "groups": 0, "animals": 0, "clear_turnout_groups": 0, "precipitation_safe": [], "state_sequence": []}

func _initialize() -> void:
	_main.call_deferred()

func _check(ok: bool, label: String, extra: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label, " ", extra)

func _main() -> void:
	var inventory: Variant = JSON.parse_string(FileAccess.get_file_as_string(INVENTORY))
	if not inventory is Dictionary or not inventory.get("households") is Array or inventory.households.size()!=12:
		_check(false, "exact #61 inventory loaded")
		quit(1)
		return
	_check(true,"exact #61 twelve proposed household rows loaded")
	for owner: Dictionary in inventory.households:
		var context := _context(owner)
		var before := JSON.stringify(owner)
		var before_input := JSON.stringify(context)
		var plan := Planner.plan_day(owner,context)
		_check(plan.get("status")=="planned" and _valid_plan(owner,context,plan),
			"synthetic clear care/route/water timeline "+String(owner.household_id), plan.get("reason",""))
		var replay := Planner.plan_day(owner,context)
		_check(JSON.stringify(replay)==JSON.stringify(plan) and JSON.stringify(owner)==before
			and JSON.stringify(context)==before_input,"same inputs replay without mutation "+String(owner.household_id))
		if plan.get("status")=="planned":
			proof.rows += 1
			proof.groups += plan.groups.size()
			for group: Dictionary in plan.groups:
				proof.animals += group.animal_ids.size()
				if _away(group):
					proof.clear_turnout_groups += 1
	_check(proof.groups==16 and proof.animals==48 and proof.clear_turnout_groups>=10,
		"all planned groups accounted, optional outings occur under clear synthetic conditions",proof.duplicate(true))
	var cow: Dictionary = inventory.households[6]
	var sheep: Dictionary = inventory.households[0]
	var poultry: Dictionary = inventory.households[1]
	var mixed: Dictionary = inventory.households[5]
	var companion: Dictionary = inventory.households[3]
	_weather_variants(cow,sheep,poultry)
	_unsafe_inputs(cow,mixed,companion)
	_state_runs(cow)
	_check(proof.rows==12,"twelve planning witnesses; zero playable households inferred")
	var r := FileAccess.open("res://build/husbandry-plan.json",FileAccess.WRITE)
	if r==null:
		_check(false,"private report location writable")
	else:
		r.store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":proof,
			"scope":"Native pure GDScript planning on authored inventory and synthetic context; no scene or save mutations."},"  "))
		r.close()
	print("LIVESTOCK_PLAN ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)

func _context(owner: Dictionary, day: int=44) -> Dictionary:
	var facilities := {}
	for g: Dictionary in owner.groups:
		facilities[g.id] = {"shelter_water_continuous":true,"dry_shelter":true,"weather_safe_refuge":true,
			"shelter_feed_ready":true,"shelter_capacity":int(g.shelter.capacity),"home_access_min":2,
			"age_separated_feed":true,"yard_available":true,"safe_bounded_route":true,"yard_water_continuous":true,
			"yard_shade_and_refuge":true,"route_water_continuous":true,"dependent_safe_yard":true,
			"rain_safe_footing":true,"to_yard_min":4,"from_yard_min":5}
	return {"day":day,"seed":829733,"dawn":360,"dusk":1158,"season":"spring","caretaker_id":owner.caretaker_id,
		"weather":[_forecast(0,1440,"clear")],"caretaker_windows":[{"start":290,"end":1215}],"facilities":facilities}

func _forecast(start: int,end: int,code: String) -> Dictionary:
	return {"start":start,"end":end,"code":code}

func _away(group: Dictionary) -> bool:
	return group.day_disposition!="shelter_feed"

func _valid_plan(owner: Dictionary, input: Dictionary, plan: Dictionary) -> bool:
	if plan.get("status")!="planned" or not plan.simulation_only or plan.groups.size()!=owner.groups.size():
		return false
	var tail := 0
	var from_place := "home_base"
	var owner_of_place := ""
	var done := {}
	var observed := {}
	var rooms := {}
	var required := 0
	for source: Dictionary in owner.groups:
		rooms[source.id] = source
	for group: Dictionary in plan.groups:
		if not rooms.has(group.group_id) or group.animal_ids.size()!=rooms[group.group_id].animals.size():
			return false
		var cursor := 0
		for interval: Dictionary in group.occupancy:
			if interval.start!=cursor or interval.end<=interval.start or interval.end>1440 or interval.water!="continuous":
				return false
			cursor = interval.end
		if cursor!=1440 or group.occupancy[0].area!="shelter" or group.occupancy[-1].area!="shelter":
			return false
		if _away(group):
			if group.occupancy.size()!=5 or group.occupancy[2].area!="yard" or group.occupancy[1].start<input.dawn or group.occupancy[3].end>input.dusk:
				return false
			var facility: Dictionary = input.facilities[group.group_id]
			if group.occupancy[1].end-group.occupancy[1].start!=facility.to_yard_min or group.occupancy[3].end-group.occupancy[3].start!=facility.from_yard_min:
				return false
			# No hazard overlaps with this actual excursion, including the route.
			for weather: Dictionary in input.weather:
				var allow: bool = weather.code=="clear" or (weather.code=="light_rain"
					and group.species in ["cattle","sheep","goat"] and group.companions.is_empty()
					and facility.rain_safe_footing)
				if not allow and group.occupancy[1].start<weather.end and group.occupancy[3].end>weather.start:
					return false
		required += (2 if group.species in ["dog","cat"] else 3)+(2 if _away(group) else 0)
		observed[group.group_id] = group.occupancy
	for row: Dictionary in plan.appointments:
		if not rooms.has(row.group_id) or row.start<tail or row.end<=row.start or row.caretaker_id!=owner.caretaker_id:
			return false
		if row.from!=from_place or (row.from!="home_base" and row.group_id!=owner_of_place):
			return false
		var allowed := false
		for available: Dictionary in input.caretaker_windows:
			if row.start>=available.start and row.end<=available.end:
				allowed = true
		if not allowed:
			return false
		if row.receipt!="":
			if done.has(row.receipt):
				return false
			done[row.receipt] = true
			var in_area := false
			for span: Dictionary in observed[row.group_id]:
				if row.start>=span.start and row.end<=span.end and span.area==(row.from if row.from==row.to else "route"):
					in_area = true
			if not in_area:
				return false
		tail = row.end
		from_place = row.to
		owner_of_place = row.group_id
	return required==done.size() and required==plan.required_receipts.size() and from_place=="home_base"

func _weather_variants(cow: Dictionary,sheep: Dictionary,poultry: Dictionary) -> void:
	for condition: String in ["heavy_rain","snow","high_wind","heat","wet_ground","unknown"]:
		var ctx := _context(cow)
		ctx.weather = [_forecast(0,1440,condition)]
		var blocked_yard := Planner.plan_day(cow,ctx)
		var ok := _valid_plan(cow,ctx,blocked_yard) and not _away(blocked_yard.groups[0])
		_check(ok,"all day "+condition+" preserves three rounds and water indoors")
		if ok:
			proof.precipitation_safe.append(condition)
	var summer := _context(cow)
	summer.season = "summer"
	summer.weather = [_forecast(0,790,"clear"),_forecast(790,1440,"heat")]
	var dawn_turnout := Planner.plan_day(cow,summer)
	_check(_valid_plan(cow,summer,dawn_turnout) and _away(dawn_turnout.groups[0]) and dawn_turnout.groups[0].occupancy[3].end<=790,
		"clear morning grazing, actual return before forecast heat",dawn_turnout.get("groups",[]))
	var later := _context(cow)
	later.weather = [_forecast(0,750,"heavy_rain"),_forecast(750,1440,"clear")]
	var after_rain := Planner.plan_day(cow,later)
	_check(_valid_plan(cow,later,after_rain) and _away(after_rain.groups[0]) and after_rain.groups[0].occupancy[1].start>=750,
		"adapted outing after weather clears; no crossing the wet period")
	var winter := _context(cow)
	winter.season = "winter"
	var winter_day := Planner.plan_day(cow,winter)
	_check(_valid_plan(cow,winter,winter_day) and not _away(winter_day.groups[0]),"conservative winter shelter even under clear input")
	var wet := _context(sheep)
	wet.weather = [_forecast(0,1440,"light_rain")]
	var lambs := Planner.plan_day(sheep,wet)
	var adults := sheep.duplicate(true)
	adults.groups[0].animals.pop_back()
	var adults_plan := Planner.plan_day(adults,wet)
	_check(_valid_plan(sheep,wet,lambs) and not _away(lambs.groups[0])
		and _valid_plan(adults,wet,adults_plan) and _away(adults_plan.groups[0]),
		"verified adult-only light rain exception never separates lamb from its dam")
	wet.facilities[sheep.groups[0].id].rain_safe_footing = false
	var slippery := Planner.plan_day(adults,wet)
	_check(_valid_plan(adults,wet,slippery) and not _away(slippery.groups[0]),"unverified footing shelters the adults too")
	var coop := _context(poultry)
	coop.weather = [_forecast(0,1440,"light_rain")]
	var hens := Planner.plan_day(poultry,coop)
	_check(_valid_plan(poultry,coop,hens) and not _away(hens.groups[0]),"poultry/chicks do not use ruminant drizzle condition")

func _unsafe_inputs(cow: Dictionary,mixed: Dictionary,companion: Dictionary) -> void:
	var cid: String = cow.groups[0].id
	for mode: String in ["shelter_water_continuous","dry_shelter","weather_safe_refuge","shelter_feed_ready","age_separated_feed"]:
		var input := _context(cow)
		input.facilities[cid][mode] = false
		var p := Planner.plan_day(cow,input)
		_check(p.status=="blocked" and p.get("group_id")==cid and p.appointments.is_empty()
			and p.required_receipts.is_empty() and not p.has("state_if_completed"),"fail closed rather than invent "+mode)
	for mode: String in ["yard_water_continuous","route_water_continuous","dependent_safe_yard","yard_available","safe_bounded_route","yard_shade_and_refuge"]:
		var input := _context(cow)
		input.facilities[cid][mode] = false
		var p := Planner.plan_day(cow,input)
		_check(_valid_plan(cow,input,p) and not _away(p.groups[0]),"blocked turnout leaves continuous shelter care: "+mode)
	var absent := _context(cow)
	absent.facilities.clear()
	_check(Planner.plan_day(cow,absent).status=="blocked","design registry row alone is not a world facility")
	var invalid := _context(cow)
	invalid.facilities[cid].to_yard_min = 0
	var p := Planner.plan_day(cow,invalid)
	_check(_valid_plan(cow,invalid,p) and not _away(p.groups[0]),"zero/teleport-equivalent route rejected")
	invalid.facilities[cid].shelter_capacity = 1
	_check(Planner.plan_day(cow,invalid).status=="blocked","verified shelter capacity fail closed")
	var contradictory := _context(cow)
	contradictory.facilities[cid].shelter_water_continuous = "true"
	_check(Planner.plan_day(cow,contradictory).reason=="shelter_water_unverified","truthy strings do not confirm water")
	var inaccessible := _context(cow)
	inaccessible.caretaker_windows = [{"start":360,"end":369},{"start":720,"end":729},{"start":1100,"end":1109}]
	_check(Planner.plan_day(cow,inaccessible).reason=="essential_round_does_not_fit","unavailable caretaker never gets impossible duties")
	var mismatch := _context(mixed)
	mismatch.caretaker_id = "other_person"
	_check(Planner.plan_day(mixed,mismatch).reason=="caretaker_mismatch","authored caretaker stable identity required")
	var corrupt := cow.duplicate(true)
	corrupt.groups[0].animals[1].guardian_id = "foreign_dam"
	_check(Planner.plan_day(corrupt,_context(cow)).reason=="inventory_group_invalid","foreign guardian fails atomically")
	var duplicate := mixed.duplicate(true)
	duplicate.groups[1].shelter.id = duplicate.groups[0].shelter.id
	_check(Planner.plan_day(duplicate,_context(mixed)).reason=="inventory_group_invalid","one shelter cannot host incompatible sibling groups")
	var broken := _context(cow)
	broken.weather = [_forecast(0,500,"clear"),_forecast(501,1440,"clear")]
	_check(Planner.plan_day(cow,broken).reason=="forecast_or_caretaker_windows_invalid","forecast gap not silently labelled clear")
	broken.weather = [_forecast(0,600,"clear"),_forecast(599,1440,"clear")]
	_check(Planner.plan_day(cow,broken).reason=="forecast_or_caretaker_windows_invalid","overlapping forecast rejected")
	broken.weather = [_forecast(0,1440,"clear")]
	broken.day = 1.5
	_check(Planner.plan_day(cow,broken).reason=="calendar_invalid","non-integral day rejected")
	broken.day = 44
	broken.dusk = 1440
	_check(Planner.plan_day(cow,broken).reason=="daylight_invalid","horizon overrun rejected")
	var dog_ctx := _context(companion)
	var dog_plan := Planner.plan_day(companion,dog_ctx)
	var dog_refuge := false
	if _valid_plan(companion,dog_ctx,dog_plan):
		for group: Dictionary in dog_plan.groups:
			if group.species=="dog":
				dog_refuge = not _away(group) and group.turnout_reason=="companion_refuge"
	_check(dog_refuge,"dog group keeps refuge routine distinct from grouped livestock turnout")

func _state_runs(cow: Dictionary) -> void:
	var owner_id: String = cow.groups[0].id
	var first_ctx := _context(cow,210)
	first_ctx.weather = [_forecast(0,1440,"snow")]
	var first := Planner.plan_day(cow,first_ctx)
	if not _valid_plan(cow,first_ctx,first):
		_check(false,"saved-shaped multi-day witness setup")
		return
	var short: Array = first.required_receipts.duplicate()
	short.pop_back()
	var duplicate: Array = first.required_receipts.duplicate()
	duplicate[0] = duplicate[1]
	_check(Planner.confirm_simulated_day(first,short).reason=="receipt_set_incomplete"
		and Planner.confirm_simulated_day(first,duplicate).reason=="receipt_set_invalid",
		"incomplete or replayed care receipt cannot commit history")
	var acknowledged := Planner.confirm_simulated_day(first,first.required_receipts)
	if acknowledged.get("status")!="simulated_day_acknowledged":
		_check(false,"complete simulated receipts acknowledged")
		return
	var preceding: Dictionary = JSON.parse_string(JSON.stringify(acknowledged.state))
	var source_state := JSON.stringify(preceding)
	var wet := _context(cow,211)
	wet.weather = [_forecast(0,1440,"heavy_rain")]
	var second := Planner.plan_day(cow,wet,preceding)
	var again := Planner.plan_day(cow,wet,preceding)
	_check(_valid_plan(cow,wet,second) and JSON.stringify(second)==JSON.stringify(again)
		and JSON.stringify(preceding)==source_state and second.state_if_completed.groups[owner_id].shelter_streak==2,
		"JSON save-shaped 210 snow to 211 rain replay and history continuation")
	_check(Planner.plan_day(cow,_context(cow,212),preceding).reason=="history_invalid",
		"nonconsecutive day cannot silently advance history")
	var next := _context(cow,212)
	var wet_ack := Planner.confirm_simulated_day(second,second.required_receipts)
	var third := Planner.plan_day(cow,next,wet_ack.get("state",{}))
	_check(_valid_plan(cow,next,third) and _away(third.groups[0]) and third.state_if_completed.groups[owner_id].shelter_streak==0
		and third.state_if_completed.groups[owner_id].last_turnout_day==212,
		"day 212 fair-weather option clears streak only with accepted future receipt")
	_check(JSON.stringify(first.appointments)!=JSON.stringify(second.appointments),
		"seeded daily timing changes while required care survives")
	proof.state_sequence = [210,211,212]
