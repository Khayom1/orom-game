extends RefCounted
## Fractional game minutes = elapsed real seconds. Each route departure is
## finite and reproducible across nearby streaming. No invented residents or
## extra owner-car roster entries; below are service/commuter *vehicle slots*.
const DAY:=1440
const FIRST:=342 # 05:42 first village departure
const LAST:=1197 # last evening town departure
const MAX_ACTIVE:=2
const MAX_NEAR:=1
const CADENCE:=57
const PRESETS:=[
	{"model":"opel_astra_g","tint":"ddd5ba","role":&"regional_civilian","driver_model":4,"driver_id":&"regional_driver","label":"","stripe":"7d796a"},
	{"model":"toyota_corolla_s_2012","tint":"777f81","role":&"regional_civilian","driver_model":0,"driver_id":&"regional_driver","label":"","stripe":"637077"},
	{"model":"opel_astra_g","tint":"9daba2","role":&"regional_courier","driver_model":4,"driver_id":&"regional_driver","label":"БОР","stripe":"61513d"},
	{"model":"opel_astra_g","tint":"a69d8f","role":&"regional_civilian","driver_model":0,"driver_id":&"regional_driver","label":"","stripe":"736957"},
]
static func candidates(minute:float,router:RefCounted,delays:Dictionary={},extra_solo:bool=false)->Array:
	var out:Array=[]
	var day:=floori(minute/DAY)
	for day_index in [day-1,day]:
		for direction in 2:
			var track:RefCounted=router.outbound if direction==0 else router.inbound
			var first:=FIRST+(23 if direction==1 else 0)
			for n in range(ceili(float(LAST-first+1)/CADENCE)):
				var depart:int=day_index*DAY+first+n*CADENCE
				var id:int=day_index*100+direction*32+n
				_append(out,minute,track,delays,direction,depart,id)
				# Preserve original IDs/times. Mid-gap daytime departures use a
				# disjoint ID range; never alter the Friends wire timetable.
				if extra_solo and n%2==0 and depart+28<=day_index*DAY+LAST:
					_append(out,minute,track,delays,direction,depart+28,day_index*100+64+direction*16+floori(n*.5))
	return out

static func _append(out:Array,minute:float,track:RefCounted,delays:Dictionary,direction:int,depart:int,id:int)->void:
	var age:=minute-float(depart)-float(delays.get(id,0.))
	if age<0. or age>track.seconds+18.:return
	var style:=posmod(id+(2 if direction==1 else 0),PRESETS.size())
	var s:float=track.estimate(age)
	out.append({"id":id,"direction":direction,"depart":depart,"station":s,"style":style,"complete":s>=track.limit_m-.03})
