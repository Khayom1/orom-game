extends RefCounted
## Pure Solo district day. 60 real seconds = one game hour. No player meters,
## no driving condition, and no world nodes are needed to resolve a delivery.
const DAY := 1440
const START := 7 * 60 + 56
const DISPATCH := 8 * 60
const TRANSIT := 24
const SORT := 6
const CLOSE := 17 * 60
const DOCKET_PAY := 12
const BUS_DISPATCHER := &"bus_dispatcher"
const BUS_DISPATCHER_MODEL := 4
const TAXI_INTERVAL := 120
const TAXI_SHIFT_LEAD := 10
const TAXI_SHIFT_TAIL := 101
# Stable civilian ID, authentic site key and public outdoor duty times.
# Offset phases prevent workers switching posts together. These are staging,
# rounds and greeting only, not simulated lessons, medicine, or purchases.
const SERVICES := {
	&"school_keeper": ["school", false, "Нозими мактаби Ёзғанд", 420, 900, 28, 6],
	&"clinic_attendant": ["clinic", false, "Корманди бунгоҳи тиббӣ", 450, 1050, 33, 9],
	BUS_DISPATCHER: ["bus", false, "Навбатдори истгоҳи Ёзғанд", 400, 1120, 26, 11],
	&"water_keeper": ["water", false, "Нигоҳбони обтаъминкунӣ", 435, 965, 34, 14],
	&"panj_grocery_clerk": ["shop", true, "Корманди мағозаи Панҷ", 500, 1080, 30, 6],
	&"panj_pharmacy_assistant": ["pharmacy", true, "Ёрдамчии дорухонаи Панҷ", 475, 1070, 31, 10],
	&"panj_hospital_orderly": ["hospital", true, "Ёрдамчии беморхонаи Панҷ", 410, 1170, 37, 15],
}
var elapsed := 0.0
var docket_day := -1
var last_completion_day := -1
var payments := 0
# Single in-tree representation of the dispatcher across both districts.
# Not serialized: the calendar rebuilds residency, and freed streamed
# bodies drop their lease without owning each other or the district.
var _dispatcher_body: WeakRef
var earned_somoni: int:
	get: return payments * DOCKET_PAY

func advance(seconds: float) -> void:
	if is_finite(seconds) and seconds > 0.0:
		elapsed += seconds

func now() -> int:
	return START + floori(elapsed)

func dispatcher_present() -> bool:
	var body := _dispatcher_body.get_ref() as Node if _dispatcher_body else null
	return is_instance_valid(body) and body.is_inside_tree()

func set_dispatcher_body(body: Node) -> void:
	assert(not dispatcher_present())
	_dispatcher_body = weakref(body)

static func _market_departure(day:int) -> int:
	return DISPATCH + (12 if posmod(day, 3) == 1 else 0)

static func taxi_service_window(absolute_minute:int) -> Vector2i:
	var first := _market_departure(floori(float(absolute_minute)/DAY)) + TRANSIT + SORT
	var minute := posmod(absolute_minute, DAY)
	if minute < first or minute >= CLOSE: return Vector2i(-1, 0)
	var age := posmod(minute-first, TAXI_INTERVAL)
	return Vector2i(absolute_minute-age, age)

static func at(absolute_minute: int) -> Dictionary:
	var day := floori(float(absolute_minute) / DAY)
	var minute := posmod(absolute_minute, DAY)
	# Every third market day has an extra loading round at the village shop.
	# The bazaar cannot display its fresh consignment before arrival + sorting.
	var departure := _market_departure(day)
	var arrival := departure + TRANSIT
	var open := arrival + SORT
	var cargo := &"stored"
	var loader := &"off_shift"
	var seller := &"off_shift"
	if minute >= 7 * 60 + 45 and minute < departure:
		loader = &"loading"
	if minute >= departure and minute < 16 * 60:
		loader = &"shop_shift"
	if minute >= departure:
		cargo = &"in_transit" if minute < arrival else &"delivered"
	if minute >= DISPATCH and minute < CLOSE:
		if minute < arrival:
			seller = &"awaiting_delivery"
		elif minute < open:
			seller = &"sorting"
		else:
			seller = &"selling"
	var shift := {"day": day, "minute": minute, "lot": day, "departure": departure,
		"arrival": arrival, "open": open, "cargo": cargo, "loader": loader,
		"seller": seller, "stall_open": seller == &"selling"}
	for role: StringName in SERVICES:
		var spec: Array = SERVICES[role]
		var begin := int(spec[3])
		var end := int(spec[4])
		var phase := posmod(minute - begin + int(spec[6]), int(spec[5]))
		var duty := &"off_shift"
		if minute >= begin and minute < end:
			if minute < begin + 6 or minute >= end - 6: duty = &"handover"
			else: duty = &"inspection" if phase < 9 else &"on_duty"
		# The local dispatch clerk drives the Panj market loop instead of
		# working at the Yozgand depot during the reserved shift. Include
		# turnaround after the last departure; the visual lease also covers
		# unexpected live delays without creating a second visible person.
		if role == BUS_DISPATCHER:
			var last_taxi := CLOSE-1-posmod(CLOSE-1-open, TAXI_INTERVAL)
			if minute >= open-TAXI_SHIFT_LEAD and minute < last_taxi+TAXI_SHIFT_TAIL:
				duty = &"taxi_shift"
		# Legacy keys are retained for compatibility with existing room replicas
		# and saves. No guard is generated at a water tap; actual named teachers
		# now own the two village classrooms, not a separate school gate guard.
		if role in [&"water_keeper",&"school_keeper"]:duty=&"off_shift"
		shift[role] = duty
	return shift

# Staff periodically walk back to check stock. Keep one canonical post policy
# for both nearby bodies and workers materialized after an offscreen visit.
static func post(shift: Dictionary, role: StringName) -> int:
	var since: int
	match shift[role]:
		&"selling":
			since = posmod(int(shift.minute) - int(shift.open),16)
			return 1 if since >= 8 and since < 12 else 2
		&"shop_shift":
			since = posmod(int(shift.minute) - int(shift.departure),18)
			return 1 if since >= 10 and since < 14 else 2
		&"sorting", &"loading", &"inspection":
			return 1
		&"on_duty":
			return 2
	return 0

# Paperwork is independent of the regular cargo shipment. Accept only when
# the village shop works; an accepted delivery never expires. Both ends use
# the same market timeline as the ambient workers. Existing Solo checkpoints
# save the ledger, and the total still is not a spendable game wallet.
func docket_status(site: StringName, shift: Dictionary) -> StringName:
	var day := int(shift.day)
	if site == &"dropbox":
		if docket_day < 0: return &"empty_hands"
		return &"daytime_counter" if shift.stall_open else &"drop_in"
	if site == &"loader":
		if docket_day >= 0: return &"carry"
		if day <= last_completion_day: return &"done_today"
		if shift.loader == &"off_shift": return &"shop_closed"
		return &"offer"
	if site == &"seller":
		if not shift.stall_open:
			return &"wait_next" if int(shift.minute) >= CLOSE else &"wait_open"
		if docket_day >= 0: return &"hand_in"
		return &"market_open"
	return &""

func handle_docket(site: StringName, shift: Dictionary) -> StringName:
	var action := docket_status(site, shift)
	match action:
		&"offer":
			docket_day = int(shift.day)
			return &"accepted"
		&"hand_in", &"drop_in":
			docket_day = -1
			last_completion_day = int(shift.day)
			payments += 1
			return &"paid" if action == &"hand_in" else &"paid_dropbox"
	return action
