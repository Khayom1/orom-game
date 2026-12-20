extends RefCounted
## Pure Solo district day. 60 real seconds = one game hour. No player meters,
## no driving condition, and no world nodes are needed to resolve a delivery.
const DAY := 1440
const START := 7 * 60 + 56
const DISPATCH := 8 * 60
const TRANSIT := 24
const SORT := 6
const CLOSE := 17 * 60
var elapsed := 0.0

func advance(seconds: float) -> void:
	if is_finite(seconds) and seconds > 0.0:
		elapsed += seconds

func now() -> int:
	return START + floori(elapsed)

static func at(absolute_minute: int) -> Dictionary:
	var day := floori(float(absolute_minute) / DAY)
	var minute := posmod(absolute_minute, DAY)
	# Every third market day has an extra loading round at the village shop.
	# The bazaar cannot display its fresh consignment before arrival + sorting.
	var extra := 12 if posmod(day, 3) == 1 else 0
	var departure := DISPATCH + extra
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
	return {"day": day, "minute": minute, "lot": day, "departure": departure,
		"arrival": arrival, "open": open, "cargo": cargo, "loader": loader,
		"seller": seller, "stall_open": seller == &"selling"}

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
		&"sorting", &"loading":
			return 1
	return 0
