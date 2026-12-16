extends RefCounted
## Fictional gameplay scheduling only. This module does not feed, diagnose,
## breed or manage real animals, assign ownership or persist inventory.
enum Intent { DORMANT, WAIT_DAM, FOLLOW_DAM, FORAGE, WATER, REST, SHELTER }

const DAM_LEAVE_RANGE := 3.35
const DAM_REJOIN_RANGE := 1.80

static func decide(hour: float, weather_shelter: bool, calf: bool, dam_available: bool,
		dam_gap: float, previous: int) -> int:
	if not is_finite(hour):
		return Intent.DORMANT
	if calf:
		if not dam_available or not is_finite(dam_gap):
			return Intent.WAIT_DAM
		var follow_at := DAM_REJOIN_RANGE if previous == Intent.FOLLOW_DAM else DAM_LEAVE_RANGE
		if dam_gap > follow_at:
			return Intent.FOLLOW_DAM
	if weather_shelter or hour < 6.0 or hour >= 19.2:
		return Intent.SHELTER
	if (hour >= 10.5 and hour < 11.6) or (hour >= 16.0 and hour < 16.8):
		return Intent.WATER
	if hour >= 12.0 and hour < 14.0:
		return Intent.REST
	return Intent.FORAGE


static func travel_speed(intent: int, calf: bool, dam_gap: float) -> float:
	if intent < Intent.FOLLOW_DAM:
		return 0.0
	if not calf:
		return .88 if intent == Intent.FORAGE else 1.12
	if intent == Intent.FOLLOW_DAM:
		return lerpf(.72, 1.22, smoothstep(DAM_REJOIN_RANGE, 5.5, dam_gap))
	return .68 if intent == Intent.FORAGE else .92
