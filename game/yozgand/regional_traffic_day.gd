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
static func candidates(minute:float,router:RefCounted,delays:Dictionary={})->Array:
	var out:Array=[]
	var day:=floori(minute/DAY)
	for day_index in [day-1,day]:
		for direction in 2:
			var track:RefCounted=router.outbound if direction==0 else router.inbound
			var duration:float=track.seconds
			var first:=FIRST+(23 if direction==1 else 0)
			for n in range(ceili(float(LAST-first+1)/CADENCE)):
				var depart:int=day_index*DAY+first+n*CADENCE
				var id:int=day_index*100+direction*32+n
				var age:=minute-float(depart)-float(delays.get(id,0.))
				if age<0. or age>duration+18.:continue
				var style:=posmod(id+(2 if direction==1 else 0),PRESETS.size())
				var s:float=track.estimate(age)
				out.append({"id":id,"direction":direction,"depart":depart,"station":s,"style":style,"complete":s>=track.limit_m-.03})
	return out
