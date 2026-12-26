extends RefCounted
## Fractional game minutes = elapsed real seconds. Each route departure is
## finite and reproducible across nearby streaming. No invented residents or
## extra owner-car roster entries; below are service/commuter *vehicle slots*.
const DAY:=1440
const FIRST:=342 # 05:42 first village departure
const LAST:=1197 # last evening town departure
const MAX_ACTIVE:=4
const DENSE_ID_BASE:=1000000000
const DENSE_DAY_STRIDE:=256
const MAX_NEAR:=1
const CADENCE:=57
const EVEN_GAPS:=[14,43]
const ODD_GAPS:=[19,38]
const TERMINAL_GRACE:=18.
const PRESETS:=[
	{"model":"opel_astra_g","tint":"ddd5ba","role":&"regional_civilian","driver_model":4,"driver_id":&"regional_driver","label":"","stripe":"7d796a"},
	{"model":"toyota_corolla_s_2012","tint":"777f81","role":&"regional_civilian","driver_model":0,"driver_id":&"regional_driver","label":"","stripe":"637077"},
	{"model":"opel_astra_g","tint":"9daba2","role":&"regional_courier","driver_model":4,"driver_id":&"regional_driver","label":"БОР","stripe":"61513d"},
	{"model":"opel_astra_g","tint":"a69d8f","role":&"regional_civilian","driver_model":0,"driver_id":&"regional_driver","label":"","stripe":"736957"},
]
# Supplemental IDs are private to Solo; original Friends trip IDs and times
# remain untouched even when crossing midnight or re-entering a streamed road.
static func trip_day(id:int)->int:
	return floori(float(id-DENSE_ID_BASE)/DENSE_DAY_STRIDE) if id>500000000 else floori(float(id)/100.)
static func dense_trip(id:int)->bool:return id>500000000
static func candidates(minute:float,router:RefCounted,delays:Dictionary={},extra_solo:bool=false)->Array:
	var out:Array=[]
	var day:=floori(minute/DAY)
	# Delays only postpone departures. Include the latest supplemental
	# slot and the longest recorded delay when pruning expired groups.
	var longest:=0.
	for id:int in delays:longest=maxf(longest,float(delays[id]))
	for day_index:int in [day-1,day]:
		var local_minute:=minute-day_index*DAY
		if local_minute<FIRST:continue
		for direction in 2:
			var track:RefCounted=router.outbound if direction==0 else router.inbound
			var first:=FIRST+(23 if direction==1 else 0)
			var earliest:=local_minute-longest-float(track.seconds)-TERMINAL_GRACE
			if earliest>LAST:continue
			var start:=maxi(0,floori((earliest-first)/CADENCE))
			var last:=floori((minf(local_minute,LAST)-first)/CADENCE)
			for n in range(start,last+1):
				var depart:int=day_index*DAY+first+n*CADENCE
				var id:int=day_index*100+direction*32+n
				_append(out,minute,track,delays,direction,depart,id)
				# Preserve original IDs/times. Mid-gap daytime departures use a
				# disjoint ID range; never alter the Friends wire timetable.
				if extra_solo and n%2==0 and depart+28<=day_index*DAY+LAST:
					_append(out,minute,track,delays,direction,depart+28,day_index*100+64+direction*16+floori(n*.5))
				if extra_solo:
					# Keep the original 57/28 minute launches; split their long
					# gaps into 14–19 second real-time daylight headways.
					# No extra night departures, no infinite catch-up queue.
					var gaps:Array=EVEN_GAPS if n%2==0 else ODD_GAPS
					for k in gaps.size():
						var extra_depart:int=depart+int(gaps[k])
						if extra_depart>day_index*DAY+LAST:continue
						var new_id:int=DENSE_ID_BASE+day_index*DENSE_DAY_STRIDE+direction*64+n*2+k
						_append(out,minute,track,delays,direction,extra_depart,new_id)
	return out

static func _append(out:Array,minute:float,track:RefCounted,delays:Dictionary,direction:int,depart:int,id:int)->void:
	var age:=minute-float(depart)-float(delays.get(id,0.))
	if age<0. or age>track.seconds+TERMINAL_GRACE:return
	var style:=posmod(id+(2 if direction==1 else 0),PRESETS.size())
	var s:float=track.estimate(age)
	out.append({"id":id,"direction":direction,"depart":depart,"station":s,"style":style,"complete":s>=track.limit_m-.03})
