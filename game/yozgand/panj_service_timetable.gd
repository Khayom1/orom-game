extends RefCounted
## Fictional municipal rounds for the two authored Panj streets. Times are game
## minutes (one minute per real second), not promises about real town services.
## The four player-owned cars and their network slots never enter this ledger.
const DAY := 1440
const ROLES := [&"clinic_transport", &"civic_reception", &"market_supply"]
# Identify the specific curb by function. These are *road* locations linked
# to existing pedestrian approaches, NOT vehicle routes into doors or stalls.
# All positions are local to the same Panj origin as the resident taxi.
const CURBS := {
	&"health_transfer":Vector3(-4.3,0,-73.0),
	&"pharmacy_link":Vector3(5.7,0,-71.25),
	&"civic_documents":Vector3(11.95,0,-38.35),
	&"school_stores":Vector3(-12.40,0,-45.1),
	&"merchant_stand":Vector3(13.6,0,-56.75),
	&"service_yard":Vector3(-13.0,0,-16.0),
}
const RUNS := {
	&"western_shared_taxi":{
		"departures":[393,631,879,1120],"window":224,
		"home":&"highway_transfer","stops":[&"west_homes",&"field_gate"],
		"speed":6.75,"dwell":[8.,7.],"tint":"c6c5ac","stripe":"766236",
		"label":"ТАКСӢ","driver_model":0,"driver_id":&"yozgand_west_route_driver"},
	&"clinic_transport":{
		"departures":[394,645,844,1070],
		"home":&"health_transfer","stops":[&"pharmacy_link",&"civic_documents"],
		"speed":4.25,"dwell":[7.,10.],"tint":"dce0db","stripe":"489187",
		"label":"ТИБ","driver_model":0,"driver_id":&"panj_clinic_route_driver"},
	&"civic_reception":{
		"departures":[451,630,820,1035],
		"home":&"civic_documents","stops":[&"service_yard",&"school_stores"],
		"speed":3.75,"dwell":[8.,8.],"tint":"dce3df","stripe":"376788",
		"label":"МИЛИТСИЯ","driver_model":4,"driver_id":&"panj_civic_route_driver"},
	&"market_supply":{
		"departures":[357,552,762,972],
		"home":&"merchant_stand","stops":[&"service_yard",&"health_transfer"],
		"speed":3.9,"dwell":[9.,11.],"tint":"b48d6a","stripe":"644633",
		"label":"БОР","driver_model":4,"driver_id":&"panj_market_route_driver"},
}
const START_DWELL := 3.
const WINDOW := 115

static func window(role:StringName,minute:int)->Vector2i:
	if minute<0 or not RUNS.has(role): return Vector2i(-1,0)
	var tod:=posmod(minute,DAY)
	for i in range(RUNS[role].departures.size()-1,-1,-1):
		var start:int=RUNS[role].departures[i]
		if start<=tod:
			if tod-start<int(RUNS[role].get("window",WINDOW)): return Vector2i(minute-tod+start,tod-start)
			break
	return Vector2i(-1,0)

# Ordered progress from the home curb, not "teleport to the next stop".
# One circular road, several public services, each stop exactly once per run.
static func service_plan(role:StringName,guide:Curve3D)->Dictionary:
	var row:Dictionary=RUNS[role]
	var length:=guide.get_baked_length()
	var origin:=guide.get_closest_offset(CURBS[row.home])
	var stops:Array=[]
	for i in row.stops.size():
		var name_key:StringName=row.stops[i]
		var offset:=guide.get_closest_offset(CURBS[name_key])
		stops.append({"offset":fposmod(offset-origin,length),"key":name_key,"dwell":float(row.dwell[i])})
	stops.sort_custom(func(a,b):return a.offset<b.offset)
	stops.append({"offset":length,"key":row.home,"dwell":2.})
	return {"origin":origin,"length":length,"stops":stops}

# Resolve a distant dispatch with arithmetic only. No shape/server RID, mesh,
# driver, physics query, or scene instantiation for a faraway scheduled car.
static func virtual_trip(plan:Dictionary,max_speed:float,age:float)->Dictionary:
	var left:=age;var s:=0.;var dwell:=START_DWELL;var done:=0
	for stop:Dictionary in plan.stops:
		if left<=dwell:return {"s":s,"next":done,"wait":dwell-left,"complete":false}
		left-=dwell
		var distance:=float(stop.offset)-s
		var travel:=distance/(max_speed*.85)+1.85
		if left<travel:return {"s":s+distance*left/travel,"next":done,"wait":0.,"complete":false}
		left-=travel;s=stop.offset;done+=1;dwell=stop.dwell
	return {"s":s,"next":done,"wait":maxf(0.,dwell-left),"complete":left>=dwell}
