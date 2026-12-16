extends RefCounted
## Disconnected successor for the pure distant activity choice only.
## No callbacks, cache, world mutation, schedule/route/state transition, or launcher.
## Stock near and public service readers are intentionally not replaced.

static func _night(value: Dictionary,profile_by_id: Dictionary,hour: float) -> bool:
	var model: int=profile_by_id[value.id].model
	return hour>=21.0+float(model%3)*.12 or hour<5.6+float(model%3)*.15

static func _shelter(rain: float,wind: float,fog: float) -> bool:return rain>.08 or wind>.73 or fog>.55

static func scheduled_open(id: String,sites: Dictionary,hour: float) -> bool:
	return hour>=6.5 and hour<16.5 if sites[id].service=="bakery" else hour>=9.0 and hour<17.5

static func _bakery_may_shop(id: String,hour: float,records: Dictionary,services: Dictionary,anchors: Dictionary) -> bool:
	# Call only for the authored bakery. Equivalent to stock service_status
	# open AND positive stock, but no unused output fields or repeated scan.
	if not (hour>=6.5 and hour<16.5) or int(services[id].stock)<=0:
		return false
	for value: Dictionary in records.values():
		if value.site!=id or value.job not in ["baker","shopkeeper","mechanic","tea_host"]:continue
		var goal_id:=id+("_staff" if value.job in ["baker","mechanic"] else "_assistant")
		if value.activity=="work" and bool(value.arrived) and value.goal==goal_id and value.position.distance_to(anchors[id].goals[goal_id].at)<.65:
			return true
	return false

static func choose_activity(value: Dictionary,records: Dictionary,sites: Dictionary,families: Dictionary,
		services: Dictionary,anchors: Dictionary,profile_by_id: Dictionary,hour: float,
		rain: float,wind: float,fog: float,clock_seconds: float) -> String:
	if float(value.get("conversation_until",0))>clock_seconds:return "conversation"
	if float(value.alarm)>.55:return "flee"
	if value.route.is_empty() and bool(value.get("sees_player",false)) and float(value.get("player_distance",100))<float(value.get("personal_space",1.25))*.57:return "yield"
	if _night(value,profile_by_id,hour):return "night_rest"
	if _shelter(rain,wind,fog):return "shelter"

	# A checked true result returns immediately, so this bool only remembers
	# a failed bakery probe. It is local to this one decision, not the frame.
	var rejected_bakery := false
	if float(value.hunger)>.57:
		if int(families[value.family].pantry)>0:return "meal"
		if sites[value.site].service=="bakery":
			if _bakery_may_shop(value.site,hour,records,services,anchors):return "shop"
			rejected_bakery=true
	# A long home/work commute must not repeatedly reverse at the same fatigue
	# threshold. Finish recovery before leaving a real resting place; a seated
	# meal may remain the same plan after its one finite portion was consumed.
	if value.activity=="meal" and bool(value.seated) and float(value.fatigue)>.38:return "meal"
	if value.activity=="home_rest" and float(value.fatigue)>.38:return "home_rest"
	if float(value.fatigue)>.79 or int(value.get("food_carried",0))>0:return "home_rest"
	if str(value.job) in ["baker","shopkeeper","mechanic","tea_host"] and scheduled_open(value.site,sites,hour):return "work"
	if (hour>=6.6 and hour<8.1) or (hour>=12.1 and hour<13.4) or (hour>=18.3 and hour<19.6) or float(value.home_need)>.75:return "family_time"
	if str(value.job) in ["garden","household"] and ((hour>=8.1 and hour<11.8) or (hour>=14.0 and hour<16.0)):
		if value.job=="garden" or float(value.wander)>.35:return "garden"
	if not rejected_bakery and sites[value.site].service=="bakery" and int(families[value.family].pantry)<3 \
			and _bakery_may_shop(value.site,hour,records,services,anchors):return "shop"
	if float(value.social)>.48:return "tea"
	if float(value.fatigue)>.50:return "home_rest"
	if float(value.wander)<.35:return "phone"
	return "walk"
